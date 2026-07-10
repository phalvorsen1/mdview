import SwiftUI
import MDViewCore

enum DocumentMenuCommand {
    case focusSearch
    case findNext
    case findPrevious
    case exportHTML
    case exportPDF
    case printDocument
    case openInEditor
    case chooseEditor
    case revealInFinder
    case copyFilePath
    case copyFileName
    case showFileInfo
    case closeCurrentTab
    case closeOtherTabs
}

@main
struct MDViewApp: App {
    @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding = false

    var body: some Scene {
        DocumentGroup(viewing: MarkdownDocument.self) { configuration in
            DocumentView(document: configuration.document, fileURL: configuration.fileURL)
                .sheet(isPresented: Binding(get: { !hasCompletedOnboarding }, set: { if !$0 { hasCompletedOnboarding = true } })) {
                    OnboardingView { hasCompletedOnboarding = true }
                }
        }
        .commands {
            SidebarCommands()
            ToolbarCommands()
            CommandGroup(after: .newItem) {
                Button("Close") { post(.closeCurrentTab) }
                    .keyboardShortcut("w", modifiers: [.command])
            }
            CommandGroup(replacing: .printItem) {
                Button("Print…") { post(.printDocument) }
                    .keyboardShortcut("p")
            }
            CommandGroup(after: .textEditing) {
                Button("Find in Document") { post(.focusSearch) }
                    .keyboardShortcut("f")
                Button("Find Next") { post(.findNext) }
                    .keyboardShortcut("g")
                Button("Find Previous") { post(.findPrevious) }
                    .keyboardShortcut("g", modifiers: [.command, .shift])
            }
            CommandGroup(after: .importExport) {
                Button("Export Rendered HTML…") { post(.exportHTML) }
                    .keyboardShortcut("e", modifiers: [.command, .shift])
                Button("Export PDF…") { post(.exportPDF) }
            }
            CommandMenu("Document") {
                Button("Open in Editor") { post(.openInEditor) }
                    .keyboardShortcut("o", modifiers: [.command, .option])
                Button("Choose Editor…") { post(.chooseEditor) }
                Button("Reveal in Finder") { post(.revealInFinder) }
                    .keyboardShortcut("r", modifiers: [.command, .option])
                Divider()
                Button("Copy Path") { post(.copyFilePath) }
                    .keyboardShortcut("c", modifiers: [.command, .option])
                Button("Copy File Name") { post(.copyFileName) }
                    .keyboardShortcut("c", modifiers: [.command, .option, .shift])
                Divider()
                Button("Show File Info") { post(.showFileInfo) }
                    .keyboardShortcut("i", modifiers: [.command, .option])
                Divider()
                Button("Close Current Tab") { post(.closeCurrentTab) }
                Button("Close Other Tabs") { post(.closeOtherTabs) }
                    .keyboardShortcut("w", modifiers: [.command, .option])
            }
        }

        Settings { SettingsView() }
    }

    private func post(_ command: DocumentMenuCommand) {
        NotificationCenter.default.post(name: .documentCommand, object: command)
    }
}

extension Notification.Name {
    static let documentCommand = Notification.Name("MDView.documentCommand")
    static let readingSettingsChanged = Notification.Name("MDView.readingSettingsChanged")
}
