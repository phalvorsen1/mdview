import AppKit
import SwiftUI
import MDViewCore

struct SettingsView: View {
    @AppStorage("theme") private var theme = ThemeID.system.rawValue
    @AppStorage("textScale") private var textScale = 1.0
    @AppStorage("readingWidth") private var readingWidth = 760.0
    @AppStorage("customCSS") private var customCSS = ""
    @State private var stylesheetMessage = "No custom stylesheet"

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SettingsCard {
                Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 12) {
                    GridRow {
                        Text("Theme")
                        Picker("Theme", selection: $theme) {
                            ForEach(ThemeID.allCases) { Text($0.displayName).tag($0.rawValue) }
                        }
                        .labelsHidden()
                        .frame(width: 170)
                    }
                    Divider().gridCellUnsizedAxes(.horizontal)
                    GridRow {
                        Text("Text size")
                        Slider(value: $textScale, in: 0.7...2, step: 0.05)
                    }
                    Divider().gridCellUnsizedAxes(.horizontal)
                    GridRow {
                        Text("Reading width")
                        Slider(value: $readingWidth, in: 520...1400, step: 20)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("Custom stylesheet")
                    .font(.headline)
                SettingsCard {
                    HStack {
                        Button("Import CSS…", action: importStylesheet)
                        Button("Remove", role: .destructive) { customCSS = ""; stylesheetMessage = "No custom stylesheet"; notifyReaders() }
                            .disabled(customCSS.isEmpty)
                        Spacer()
                        Text(stylesheetMessage)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Divider()
                    Text("Blocks @import, remote fonts, URLs, scripts, and CSS expressions.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("Privacy")
                    .font(.headline)
                SettingsCard {
                    Label {
                        Text("No analytics, accounts, or cloud sync. Remote content is blocked by default; Apple Intelligence stays on device.")
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    } icon: {
                        Image(systemName: "hand.raised")
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 24)
        .frame(width: 520, height: 390, alignment: .top)
        .background(WindowConfigurator(title: "MDView Settings", autosaveName: UIStateKeys.settingsWindowFrame))
        .onAppear { stylesheetMessage = customCSS.isEmpty ? "No custom stylesheet" : "Custom stylesheet enabled" }
        .onChange(of: theme) { notifyReaders() }
        .onChange(of: textScale) { notifyReaders() }
        .onChange(of: readingWidth) { notifyReaders() }
    }

    private func importStylesheet() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.css]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url,
              let value = try? String(contentsOf: url, encoding: .utf8) else { return }
        guard let safe = HTMLSanitizer.sanitizeCustomCSS(value) else {
            stylesheetMessage = "That stylesheet contains blocked network or executable content."
            return
        }
        customCSS = safe
        stylesheetMessage = "Using \(url.lastPathComponent)"
        notifyReaders()
    }

    private func notifyReaders() { NotificationCenter.default.post(name: .readingSettingsChanged, object: nil) }
}

private struct SettingsCard<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            content
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}
