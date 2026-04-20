import AppKit
import SwiftUI

struct PreferencesView: View {
    @ObservedObject var preferences: Preferences

    var body: some View {
        Form {
            Section {
                ForEach(EventType.allCases, id: \.self) { event in
                    HStack {
                        Toggle(isOn: enabledBinding(for: event)) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(event.displayName)
                                Text(event.shortDescription)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        leadTimeStepper(for: event)
                    }
                }
            } header: {
                HStack {
                    Text("Events")
                    Spacer()
                    Text("Lead (s)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } footer: {
                Text("Per-event lead time overrides the global default. Clear to inherit.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            Section("Global Timing") {
                Stepper(value: $preferences.leadTimeSeconds, in: 5...120, step: 5) {
                    HStack {
                        Text("Default lead time")
                        Spacer()
                        Text("\(preferences.leadTimeSeconds)s")
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }
            }

            Section {
                Toggle(isOn: $preferences.showOverlayBanners) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("In-game overlay")
                        Text("Custom banner that appears over fullscreen Dota.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Toggle(isOn: $preferences.deliverSystemNotifications) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("System notifications")
                        Text("Standard macOS banners + Notification Center history.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text("Delivery")
            }

            Section {
                Picker("Position", selection: $preferences.overlayPosition) {
                    ForEach(OverlayPosition.allCases, id: \.self) { pos in
                        Text(pos.displayName).tag(pos)
                    }
                }

                Picker("Monitor", selection: $preferences.overlayMonitor) {
                    Text("Focused Screen").tag(OverlayMonitor.focused)
                    Text("Primary Screen").tag(OverlayMonitor.primary)
                    ForEach(NSScreen.screens, id: \.localizedName) { screen in
                        Text(screen.localizedName).tag(OverlayMonitor.named(screen.localizedName))
                    }
                }
            } header: {
                Text("In-Game Overlay Placement")
            } footer: {
                Text("These settings only affect the custom in-game overlay. System notifications are positioned by macOS and always appear on the display with the menubar.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            Section {
                HStack {
                    Text("Port")
                    Spacer()
                    TextField("", value: $preferences.gsiPort, format: .number.grouping(.never))
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 90)
                        .multilineTextAlignment(.trailing)
                        .monospacedDigit()
                }
            } header: {
                Text("Game State Integration")
            } footer: {
                Text("Dota 2's gamestate_integration_dotaalerts.cfg must point at the same port.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .formStyle(.grouped)
        .frame(width: 500, height: 720)
    }

    // MARK: - Bindings

    private func enabledBinding(for event: EventType) -> Binding<Bool> {
        Binding(
            get: { preferences.enabledEvents.contains(event) },
            set: { isOn in
                var next = preferences.enabledEvents
                if isOn { next.insert(event) } else { next.remove(event) }
                preferences.enabledEvents = next
            }
        )
    }

    @ViewBuilder
    private func leadTimeStepper(for event: EventType) -> some View {
        let hasOverride = preferences.leadTimeOverrides[event] != nil
        let currentValue = preferences.leadTime(for: event)
        HStack(spacing: 4) {
            Text("\(currentValue)s")
                .font(.caption)
                .foregroundStyle(hasOverride ? .primary : .secondary)
                .monospacedDigit()
                .frame(width: 30, alignment: .trailing)
            Stepper("", value: leadOverrideBinding(for: event), in: 5...120, step: 5)
                .labelsHidden()
            if hasOverride {
                Button {
                    var overrides = preferences.leadTimeOverrides
                    overrides.removeValue(forKey: event)
                    preferences.leadTimeOverrides = overrides
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                        .font(.caption)
                }
                .buttonStyle(.plain)
                .help("Clear override, inherit default")
            }
        }
    }

    private func leadOverrideBinding(for event: EventType) -> Binding<Int> {
        Binding(
            get: { preferences.leadTime(for: event) },
            set: { newValue in
                var overrides = preferences.leadTimeOverrides
                overrides[event] = newValue
                preferences.leadTimeOverrides = overrides
            }
        )
    }
}
