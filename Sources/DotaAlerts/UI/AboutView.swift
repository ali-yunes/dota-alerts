import SwiftUI

struct AboutView: View {
    let schedulePatch: String

    var body: some View {
        VStack(spacing: 16) {
            if let icon = NSImage(named: "AppIcon") {
                Image(nsImage: icon)
                    .resizable()
                    .frame(width: 80, height: 80)
            }

            Text("Dota Alerts")
                .font(.title)
                .fontWeight(.semibold)

            Text("Version \(appVersion) (\(buildNumber))")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            Text("Schedule patch: \(schedulePatch)")
                .font(.caption)
                .foregroundStyle(.secondary)

            Divider()

            HStack(spacing: 12) {
                Button("Dota Patch Notes") {
                    if let url = URL(string: "https://www.dota2.com/patches") {
                        NSWorkspace.shared.open(url)
                    }
                }

                Button("Reset Preferences") {
                    Preferences.shared.resetAll()
                }
            }

            Text("macOS menubar companion for Dota 2 game events.\nUses Game State Integration for live clock data.")
                .font(.caption)
                .foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)
        }
        .padding(24)
        .frame(width: 320, height: 340)
    }

    private var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev"
    }

    private var buildNumber: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "—"
    }
}
