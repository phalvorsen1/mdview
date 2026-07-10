import SwiftUI

struct OnboardingView: View {
    let completion: () -> Void
    var body: some View {
        VStack(spacing: 22) {
            Image(systemName: "doc.richtext.fill").font(.system(size: 58, weight: .semibold)).symbolRenderingMode(.palette).foregroundStyle(.white, .blue).accessibilityHidden(true)
            VStack(spacing: 7) {
                Text("Welcome to MDView").font(.largeTitle.bold())
                Text("Your Markdown, beautifully rendered and entirely private.").font(.title3).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 14) {
                feature("bolt.fill", "Instant and native", "Open Markdown from Finder with real Mac windows and tabs.")
                feature("eye.slash.fill", "Private by design", "Remote resources stay blocked until you explicitly trust them.")
                feature("space", "Quick Look everywhere", "Preview Markdown from Finder without opening the app.")
            }
            VStack(spacing: 8) {
                Text("To make MDView the default, select a Markdown file in Finder, choose Get Info, select MDView under Open with, then click Change All.").font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                Button("Start Reading", action: completion).buttonStyle(.borderedProminent).controlSize(.large).keyboardShortcut(.defaultAction)
            }
        }.padding(34).frame(width: 560)
    }

    @ViewBuilder private func feature(_ symbol: String, _ title: String, _ detail: String) -> some View {
        GridRow { Image(systemName: symbol).frame(width: 28).foregroundStyle(.blue); VStack(alignment: .leading) { Text(title).font(.headline); Text(detail).foregroundStyle(.secondary) } }
    }
}

