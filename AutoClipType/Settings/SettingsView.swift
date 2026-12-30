import AppKit
import SwiftUI

struct SettingsView: View {
    @Environment(\.settingsStore) private var settings
    @Environment(AppState.self) private var appState
    @State private var characterDelay = DelaySettings.defaultCharacterDelay
    @State private var startDelay = DelaySettings.defaultStartDelay
    @State private var hotKey = HotKey.defaultTrigger
    @State private var stopOnEscape = SettingsStore.defaultStopOnEscape
    @State private var launchAtLogin = false
    @State private var settingsOpenFailed = false

    var body: some View {
        Form {
            Section(String(localized: "settings.typing")) {
                delayRow(
                    title: String(localized: "settings.characterDelay"),
                    value: delayBinding(
                        value: $characterDelay,
                        normalize: DelaySettings.clampCharacterDelay,
                        save: { settings.characterDelay = $0 }
                    ),
                    range: DelaySettings.characterDelayRange,
                    step: DelaySettings.characterDelayStep,
                    reset: resetCharacterDelay
                )

                delayRow(
                    title: String(localized: "settings.startDelay"),
                    value: delayBinding(
                        value: $startDelay,
                        normalize: DelaySettings.clampStartDelay,
                        save: { settings.startDelay = $0 }
                    ),
                    range: DelaySettings.startDelayRange,
                    step: DelaySettings.startDelayStep,
                    reset: resetStartDelay
                )
            }

            Section(String(localized: "settings.hotkey")) {
                HStack(spacing: 12) {
                    HotKeyRecorderView(hotKey: $hotKey)
                        .frame(height: 30)
                        .onChange(of: hotKey) { _, newValue in
                            settings.hotKey = newValue
                            AppServices.shared.registerCurrentHotKey()
                        }

                    Button(action: resetHotKey) {
                        Image(systemName: "arrow.counterclockwise")
                    }
                    .buttonStyle(.borderless)
                    .help(String(localized: "settings.restoreDefaults"))
                }

                Toggle("settings.stopOnEscape", isOn: $stopOnEscape)
                    .onChange(of: stopOnEscape) { _, enabled in
                        settings.stopOnEscape = enabled
                        AppServices.shared.autoClipType.updateEscapeHotKey()
                    }

                Text("settings.hotkeyStopHint")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section {
                HStack(spacing: 12) {
                    Image(systemName: appState.canPostEvents ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(appState.canPostEvents ? .green : .yellow)

                    Text(appState.canPostEvents ? String(localized: "permissions.accessibility.granted") : String(localized: "permissions.accessibility.missing"))

                    Spacer()

                    Button(String(localized: "permissions.openSystemSettings")) {
                        settingsOpenFailed = !PermissionService.openEventPostingSettings(
                            trusted: PermissionService.canPostEvents
                        )
                    }
                    .alert("permissions.openFailed", isPresented: $settingsOpenFailed) {
                        Button("permissions.dismiss", role: .cancel) {}
                    } message: {
                        Text(PermissionService.settingsInstructions)
                    }
                }
            } header: {
                Text("permissions.accessibility")
            } footer: {
                if !appState.canPostEvents {
                    Text(PermissionService.settingsInstructions)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Section {
                Toggle(String(localized: "settings.launchAtLogin"), isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, newValue in
                        settings.launchAtLogin = newValue
                        LoginItemService.setEnabled(newValue)
                    }
            } footer: {
                Text("settings.localOnlyHint")
            }
        }
        .formStyle(.grouped)
        .padding(20)
        // Fill the window; SettingsWindowController measures the content once to
        // pick the initial height, and the Form scrolls if the user shrinks it.
        .frame(
            minWidth: SettingsWindowLayout.minimumContentSize.width,
            idealWidth: SettingsWindowLayout.defaultContentSize.width,
            maxWidth: .infinity,
            minHeight: SettingsWindowLayout.minimumContentSize.height,
            maxHeight: .infinity
        )
        .navigationTitle(String(localized: "settings.title"))
        .onAppear(perform: loadState)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refreshPermissionState()
        }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didActivateApplicationNotification)) { _ in
            refreshPermissionState()
        }
    }

    private func delayRow(title: String, value: Binding<Double>, range: ClosedRange<Double>, step: Double, reset: @escaping () -> Void) -> some View {
        HStack(spacing: 12) {
            Text(title)
                .frame(width: 130, alignment: .leading)

            DelaySliderView(value: value, range: range, step: step)

            TextField(
                "",
                value: value,
                format: .number.precision(.fractionLength(0...2))
            )
            .labelsHidden()
            .textFieldStyle(.roundedBorder)
            .monospacedDigit()
            .frame(width: 76, alignment: .trailing)

            Text(String(localized: "settings.secondsUnit"))
                .foregroundStyle(.secondary)

            Button(action: reset) {
                Image(systemName: "arrow.counterclockwise")
            }
            .buttonStyle(.borderless)
            .help(String(localized: "settings.restoreDefaults"))
        }
    }

    private func delayBinding(value: Binding<Double>, normalize: @escaping (Double) -> Double, save: @escaping (Double) -> Void) -> Binding<Double> {
        Binding(
            get: { value.wrappedValue },
            set: { proposedValue in
                var currentValue = value.wrappedValue
                guard DelayValueBinding.update(&currentValue, proposedValue: proposedValue, normalize: normalize) else {
                    return
                }
                value.wrappedValue = currentValue
                save(currentValue)
            }
        )
    }

    private func resetCharacterDelay() {
        characterDelay = DelaySettings.defaultCharacterDelay
        settings.characterDelay = DelaySettings.defaultCharacterDelay
    }

    private func resetStartDelay() {
        startDelay = DelaySettings.defaultStartDelay
        settings.startDelay = DelaySettings.defaultStartDelay
    }

    private func resetHotKey() {
        hotKey = HotKey.defaultTrigger
        settings.hotKey = HotKey.defaultTrigger
        AppServices.shared.registerCurrentHotKey()
    }

    private func loadState() {
        characterDelay = settings.characterDelay
        startDelay = settings.startDelay
        hotKey = settings.hotKey
        stopOnEscape = settings.stopOnEscape
        launchAtLogin = settings.launchAtLogin
        refreshPermissionState()
    }

    private func refreshPermissionState() {
        appState.canPostEvents = PermissionService.canPostEvents
    }
}

#Preview {
    SettingsView()
        .environment(\.settingsStore, SettingsStore())
        .environment(AppState())
}

private struct SettingsStoreKey: EnvironmentKey {
    @MainActor static let defaultValue = SettingsStore()
}

extension EnvironmentValues {
    var settingsStore: SettingsStore {
        get { self[SettingsStoreKey.self] }
        set { self[SettingsStoreKey.self] = newValue }
    }
}
