import AppKit
import CoreGraphics
import Foundation

@MainActor
final class AutoClipType {
    private let settings: SettingsStore
    private let appState: AppState
    private let notificationService: NotificationService
    private var typingTask: Task<Void, Never>?
    private var typingGeneration = 0

    init(settings: SettingsStore, appState: AppState, notificationService: NotificationService) {
        self.settings = settings
        self.appState = appState
        self.notificationService = notificationService
    }

    var isTyping: Bool {
        typingTask != nil
    }

    func startTypingFromClipboard() {
        guard typingTask == nil else { return }

        guard PermissionService.isAccessibilityTrusted else {
            appState.accessibilityTrusted = false
            PermissionService.requestAccessibility()
            appState.lastErrorMessage = String(localized: "notification.accessibilityMissing.title")
            notificationService.notifyImportantError(titleKey: "notification.accessibilityMissing.title")
            return
        }

        appState.accessibilityTrusted = true

        guard let text = NSPasteboard.general.string(forType: .string), !text.isEmpty else {
            appState.lastErrorMessage = String(localized: "notification.clipboardEmpty.title")
            notificationService.notifyImportantError(titleKey: "notification.clipboardEmpty.title")
            return
        }

        let tokens = TextTokenizer.tokens(for: text)
        let startDelay = settings.startDelay
        let characterDelay = settings.characterDelay
        typingGeneration += 1
        let generation = typingGeneration

        appState.isTyping = true
        typingTask = Task { [weak self] in
            do {
                try await Task.sleep(nanoseconds: UInt64(startDelay * 1_000_000_000))
                for token in tokens {
                    try Task.checkCancellation()
                    // Finish each keystroke, including Shift release, before allowing cancellation.
                    for event in KeyboardEvents.make(for: token) {
                        event.post(tap: .cghidEventTap)
                    }
                    try await Task.sleep(nanoseconds: UInt64(characterDelay * 1_000_000_000))
                }
            } catch {
            }

            await MainActor.run {
                guard self?.typingGeneration == generation else { return }
                self?.typingTask = nil
                self?.appState.isTyping = false
            }
        }
    }

    func stopTyping() {
        typingGeneration += 1
        typingTask?.cancel()
        typingTask = nil
        appState.isTyping = false
    }
}
