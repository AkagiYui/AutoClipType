import AppKit
import CoreGraphics
import Foundation

@MainActor
final class AutoClipType {
    nonisolated static let defaultModifierReleaseTimeout: Duration = .seconds(1.5)
    nonisolated static let defaultModifierPollInterval: Duration = .milliseconds(5)

    private let settings: SettingsStore
    private let appState: AppState
    private let notificationService: NotificationService
    private let escapeHotKey: HotKeyRegistrar
    private let modifierFlagsProvider: () -> CGEventFlags
    private let modifierReleaseTimeout: Duration
    private let modifierPollInterval: Duration
    private var typingTask: Task<Void, Never>?
    private var typingGeneration = 0

    init(
        settings: SettingsStore,
        appState: AppState,
        notificationService: NotificationService,
        escapeHotKey: HotKeyRegistrar,
        modifierFlagsProvider: @escaping () -> CGEventFlags = KeyboardEvents.currentModifierFlags,
        modifierReleaseTimeout: Duration = AutoClipType.defaultModifierReleaseTimeout,
        modifierPollInterval: Duration = AutoClipType.defaultModifierPollInterval
    ) {
        self.escapeHotKey = escapeHotKey
        self.settings = settings
        self.appState = appState
        self.notificationService = notificationService
        self.modifierFlagsProvider = modifierFlagsProvider
        self.modifierReleaseTimeout = modifierReleaseTimeout
        self.modifierPollInterval = modifierPollInterval
    }

    var isTyping: Bool {
        typingTask != nil
    }

    func startTypingFromClipboard() {
        guard typingTask == nil else { return }

        guard PermissionService.canPostEvents else {
            appState.canPostEvents = false
            PermissionService.requestEventPosting()
            appState.lastErrorMessage = String(localized: "notification.accessibilityMissing.title")
            notificationService.notifyImportantError(titleKey: "notification.accessibilityMissing.title")
            return
        }

        appState.canPostEvents = true

        guard let text = NSPasteboard.general.string(forType: .string), !text.isEmpty else {
            appState.lastErrorMessage = String(localized: "notification.clipboardEmpty.title")
            notificationService.notifyImportantError(titleKey: "notification.clipboardEmpty.title")
            return
        }

        let eventSource = KeyboardEvents.makeEventSource()
        startTyping(TextTokenizer.tokens(for: text)) { token in
            // Cancellation can only interrupt typing between complete keystrokes.
            for event in KeyboardEvents.make(for: token, source: eventSource) {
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
                try await self?.waitForModifiersRelease()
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
                // Cancellation interrupts modifier wait, start delay, or the gap between keys.
            }

            guard self?.typingGeneration == generation else { return }
            self?.finishTyping()
        }
        updateEscapeHotKey()
    }

    private func waitForModifiersRelease() async throws {
        guard KeyboardEvents.hasTransientModifiers(modifierFlagsProvider()) else { return }

        let clock = ContinuousClock()
        let deadline = clock.now + modifierReleaseTimeout
        while KeyboardEvents.hasTransientModifiers(modifierFlagsProvider()) {
            try Task.checkCancellation()
            let now = clock.now
            if now >= deadline { break }
            let remaining = deadline - now
            try await Task.sleep(for: min(modifierPollInterval, remaining))
        }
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
