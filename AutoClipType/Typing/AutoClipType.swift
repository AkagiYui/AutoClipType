import AppKit
import CoreGraphics
import Foundation

@MainActor
final class AutoClipType {
    private let settings: SettingsStore
    private let appState: AppState
    private let notificationService: NotificationService
    private let escapeHotKey: HotKeyRegistrar
    private var typingTask: Task<Void, Never>?
    private var typingGeneration = 0

    init(
        settings: SettingsStore,
        appState: AppState,
        notificationService: NotificationService,
        escapeHotKey: HotKeyRegistrar
    ) {
        self.escapeHotKey = escapeHotKey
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

        startTyping(TextTokenizer.tokens(for: text)) { token in
            // Cancellation can only interrupt typing between complete keystrokes.
            for event in KeyboardEvents.make(for: token) {
                event.post(tap: .cghidEventTap)
            }
        }
    }

    func startTyping(_ tokens: [TextToken], post: @escaping (TextToken) -> Void) {
        guard typingTask == nil else { return }
        let startDelay = settings.startDelay
        let characterDelay = settings.characterDelay
        typingGeneration += 1
        let generation = typingGeneration

        appState.isTyping = true
        typingTask = Task { [weak self] in
            do {
                var delay = startDelay
                for token in tokens {
                    if delay > 0 {
                        try await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
                    } else {
                        await Task.yield()
                    }
                    try Task.checkCancellation()
                    post(token)
                    delay = characterDelay
                }
            } catch {
                // Cancellation interrupts the start delay or the gap between keys.
            }

            guard self?.typingGeneration == generation else { return }
            self?.finishTyping()
        }
        updateEscapeHotKey()
    }

    func updateEscapeHotKey() {
        guard isTyping, settings.stopOnEscape else {
            escapeHotKey.unregister()
            return
        }
        guard escapeHotKey.registeredID == nil else { return }
        let generation = typingGeneration
        let registered = escapeHotKey.registerEscape { [weak self] in
            Task { @MainActor in
                guard let self, self.typingGeneration == generation, self.isTyping,
                      self.settings.stopOnEscape else { return }
                self.stopTyping()
            }
        }
        if !registered {
            notificationService.notifyImportantError(titleKey: "notification.escapeUnavailable.title")
        }
    }

    func stopTyping() {
        typingTask?.cancel()
        finishTyping()
    }

    private func finishTyping() {
        typingGeneration += 1
        escapeHotKey.unregister()
        typingTask = nil
        appState.isTyping = false
    }
}
