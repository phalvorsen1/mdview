import AppKit
import SwiftUI
import MDViewCore

enum UIStateKeys {
    static let documentInspectorVisible = "documentInspectorVisible"
    static let documentSidebarVisible = "documentSidebarVisible"
    static let documentWindowFrame = "MDViewDocumentWindow"
    static let settingsWindowFrame = "MDViewSettingsWindow"
}

struct DocumentView: View {
    let document: MarkdownDocument
    let fileURL: URL?
    @StateObject private var model: DocumentViewModel
    @AppStorage(UIStateKeys.documentInspectorVisible) private var showInspector = false
    @State private var columnVisibility: NavigationSplitViewVisibility
    @State private var folderQuery = ""
    @State private var trustedHost = ""
    @State private var isSearchPresented = false
    @State private var hostWindow: NSWindow?

    init(document: MarkdownDocument, fileURL: URL?) {
        self.document = document; self.fileURL = fileURL
        _model = StateObject(wrappedValue: DocumentViewModel(source: document.source, fileURL: fileURL))
        let sidebarVisible = UserDefaults.standard.object(forKey: UIStateKeys.documentSidebarVisible) as? Bool ?? true
        _columnVisibility = State(initialValue: sidebarVisible ? .all : .detailOnly)
    }

    var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            sidebar
                .navigationSplitViewColumnWidth(min: 190, ideal: 250, max: 380)
        } detail: {
            VStack(spacing: 0) {
                workspaceTabs
                ZStack {
                    Color(nsColor: .windowBackgroundColor).ignoresSafeArea()
                    if let result = model.result {
                        HTMLWebView(result: result, baseURL: model.fileURL?.deletingLastPathComponent(), commands: model.commandCenter) { query, current, count in
                            model.updateFindStatus(query: query, current: current, count: count)
                        } onOpenLocalFile: { url in
                            model.open(url)
                        }
                        .accessibilityLabel("Rendered Markdown document")
                    } else if model.isRendering {
                        ProgressView("Rendering…").controlSize(.small)
                    } else {
                        ContentUnavailableView("Unable to Render", systemImage: "doc.text.magnifyingglass", description: Text(model.errorMessage ?? "The document could not be displayed."))
                    }
                }
            }
        }
        .inspector(isPresented: $showInspector) { inspector.frame(minWidth: 270, idealWidth: 320) }
        .navigationTitle(model.fileURL?.lastPathComponent ?? "Markdown")
        .background(WindowConfigurator(title: model.fileURL?.lastPathComponent ?? "Markdown", autosaveName: UIStateKeys.documentWindowFrame) { window in
            hostWindow = window
        })
        .toolbar { toolbar }
        .searchable(text: $model.searchText, isPresented: $isSearchPresented, placement: .toolbar, prompt: "Find in document")
        .onSubmit(of: .search) { model.findNext() }
        .onChange(of: model.searchText) { _, _ in model.find() }
        .onChange(of: columnVisibility) { _, value in
            UserDefaults.standard.set(value.isSidebarVisible, forKey: UIStateKeys.documentSidebarVisible)
        }
        .task(id: document.source) { model.update(source: document.source) }
        .task { model.restoreFolderAccess() }
        .onReceive(NotificationCenter.default.publisher(for: .readingSettingsChanged), perform: handleDocumentCommand)
        .onReceive(NotificationCenter.default.publisher(for: .documentCommand), perform: handleDocumentCommand)
        .alert("MDView", isPresented: errorAlertBinding) {
            Button("OK", role: .cancel) {}
        } message: { Text(model.errorMessage ?? "") }
        .frame(minWidth: 720, minHeight: 480)
    }

    private var errorAlertBinding: Binding<Bool> {
        Binding(
            get: { model.errorMessage != nil },
            set: { if !$0 { model.errorMessage = nil } }
        )
    }

    @ViewBuilder private var sidebar: some View {
        VStack(spacing: 0) {
            sidebarModePicker
            switch model.sidebarMode {
            case .outline: outline
            case .folder: folder
            case .search: searchHelp
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var sidebarModePicker: some View {
        VStack(spacing: 0) {
            HStack(spacing: 2) {
                ForEach(DocumentViewModel.SidebarMode.allCases) { mode in
                    Button {
                        model.sidebarMode = mode
                    } label: {
                        Text(mode.label)
                            .font(.callout.weight(model.sidebarMode == mode ? .semibold : .regular))
                            .lineLimit(1)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 5)
                            .foregroundStyle(model.sidebarMode == mode ? Color.white : Color.primary)
                            .contentShape(Rectangle())
                            .background {
                                if model.sidebarMode == mode {
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .fill(Color.accentColor)
                                }
                            }
                    }
                    .buttonStyle(.plain)
                    .contentShape(Rectangle())
                    .accessibilityLabel(mode.label)
                    .accessibilityAddTraits(model.sidebarMode == mode ? [.isSelected] : [])
                }
            }
            .padding(3)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .padding(.horizontal, 10)
            .padding(.bottom, 10)
            Divider()
        }
        .frame(maxWidth: .infinity)
        .background(.regularMaterial)
    }

    private var outline: some View {
        Group {
            if let items = model.result?.outline, !items.isEmpty {
                List(items) { item in
                    Button { model.scroll(to: item.id) } label: {
                        Text(item.title).lineLimit(2).padding(.leading, CGFloat(max(0, item.level - 1)) * 10)
                    }.buttonStyle(.plain).accessibilityHint("Jump to line \(item.line)")
                }.listStyle(.sidebar)
            } else { ContentUnavailableView("No Headings", systemImage: "list.bullet.indent", description: Text("Headings appear here as a document outline.")) }
        }
    }

    private var folder: some View {
        VStack(spacing: 0) {
            HStack {
                TextField("Search folder", text: $folderQuery).textFieldStyle(.roundedBorder).onSubmit { model.searchFolder(folderQuery) }
                Button { model.authorizeFolder() } label: { Image(systemName: "folder.badge.plus") }.help("Choose Folder")
            }.padding(8)
            List {
                if !model.recentFiles.isEmpty {
                    Section("Recent") {
                        ForEach(model.recentFiles) { file in
                            let info = model.fileInfo(for: file.url, among: model.recentFiles.map(\.url))
                            Button { model.openRecentFile(file) } label: {
                                FileRow(info: info, symbol: "clock")
                            }
                            .buttonStyle(.plain)
                            .help(info.help)
                            .contextMenu { fileContextMenu(url: file.url, tab: nil) }
                        }
                    }
                }
                if model.folderSearchResults.isEmpty {
                    Section {
                        ContentUnavailableView("Choose a Folder", systemImage: "folder", description: Text("Browse Markdown files and resolve local images without importing anything."))
                    }
                } else {
                    Section("Folder") {
                        ForEach(model.folderSearchResults, id: \.self) { url in
                            let info = model.fileInfo(for: url, among: model.folderSearchResults)
                            Button { model.open(url) } label: {
                                FileRow(info: info, symbol: url == model.fileURL ? "doc.text.fill" : "doc.text")
                            }
                            .buttonStyle(.plain)
                            .help(info.help)
                            .contextMenu { fileContextMenu(url: url, tab: nil) }
                        }
                    }
                }
            }
            .listStyle(.sidebar)
        }
    }

    private var workspaceTabs: some View {
        Group {
            if model.openFiles.count > 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(model.openFiles) { file in
                            let info = model.fileInfo(for: file.url, among: model.openFiles.map(\.url))
                            HStack(spacing: 6) {
                                Button { model.selectOpenFile(file) } label: {
                                    HStack(spacing: 6) {
                                        Image(systemName: file.url == model.fileURL ? "doc.text.fill" : "doc.text")
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(info.title).lineLimit(1)
                                            if let subtitle = info.subtitle {
                                                Text(subtitle).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                                            }
                                        }
                                    }
                                }
                                .buttonStyle(.plain)
                                .help(info.help)
                                .contextMenu { fileContextMenu(url: file.url, tab: file) }
                                Button { model.closeOpenFile(file) } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 10, weight: .semibold))
                                }
                                .buttonStyle(.plain)
                                .help("Close Tab")
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(file.url == model.fileURL ? Color.accentColor.opacity(0.16) : Color(nsColor: .controlBackgroundColor))
                            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                            .contextMenu { fileContextMenu(url: file.url, tab: file) }
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                }
                Divider()
            }
        }
    }

    private var searchHelp: some View {
        Text("Find in document\n\nUse the search field in the titlebar, or press ⌘F, to search this Markdown file.\n\nReturn or ⌘G moves to the next match. ⇧⌘G moves to the previous match.")
            .font(.callout)
            .foregroundStyle(.secondary)
            .lineSpacing(4)
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        if isSearchPresented || !model.searchText.isEmpty {
            ToolbarItemGroup(placement: .primaryAction) {
                Text(model.findStatus.displayText)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(model.findStatus.count == 0 && !model.searchText.isEmpty ? .red : .secondary)
                    .monospacedDigit()
                    .frame(minWidth: 70, alignment: .trailing)
                    .accessibilityLabel("Find results")
                Button { model.findPrevious() } label: {
                    Image(systemName: "chevron.up")
                }
                .help("Find Previous")
                .disabled(model.findStatus.count == 0)
                Button { model.findNext() } label: {
                    Image(systemName: "chevron.down")
                }
                .help("Find Next")
                .disabled(model.findStatus.count == 0)
            }
        }
        ToolbarItemGroup(placement: .primaryAction) {
            Button { model.zoom(by: -0.1) } label: { Image(systemName: "textformat.size.smaller") }.help("Zoom Out")
            Button { model.zoom(by: 0.1) } label: { Image(systemName: "textformat.size.larger") }.help("Zoom In")
            Menu { ForEach(ThemeID.allCases) { theme in Button { model.theme = theme } label: { if model.theme == theme { Label(theme.displayName, systemImage: "checkmark") } else { Text(theme.displayName) } } } } label: { Label("Theme", systemImage: "circle.lefthalf.filled") }
            Menu {
                Button("Summarize") { runAssistant(.summarize) }
                Button("Extract Actions") { runAssistant(.extractActions) }
                Divider(); Button("Ask Document…") { revealAssistant() }
            } label: { Label("Reading Tools", systemImage: "sparkles") }
            Menu {
                Button("Open in Editor") { model.openInEditor() }
                    .disabled(model.fileURL == nil)
                Button("Choose Editor…") { model.chooseEditorAndOpen() }
                    .disabled(model.fileURL == nil)
                Divider()
                Button("Reveal in Finder") { model.revealInFinder() }
                    .disabled(model.fileURL == nil)
                Button("Copy Path") { model.copyPath() }
                    .disabled(model.fileURL == nil)
                Button("Copy File Name") { model.copyFileName() }
                    .disabled(model.fileURL == nil)
                Divider()
                Button("Show File Info") { showInspector = true }
                    .disabled(model.fileURL == nil)
            } label: {
                Label("Open in Editor", systemImage: "square.and.pencil")
            }
            Button { showInspector.toggle() } label: { Label("Inspector", systemImage: "sidebar.right") }
        }
    }

    private var inspector: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                InspectorSection("Document") {
                    InspectorMetricRow("Words", value: model.result?.statistics.words.formatted() ?? "—")
                    InspectorDivider()
                    InspectorMetricRow("Characters", value: model.result?.statistics.characters.formatted() ?? "—")
                    InspectorDivider()
                    InspectorMetricRow("Reading time", value: "\(model.result?.statistics.readingMinutes ?? 0) min")
                    if let fileURL = model.fileURL {
                        InspectorDivider()
                        VStack(alignment: .leading, spacing: 7) {
                            Text("Location")
                                .font(.callout)
                            Text(fileURL.deletingLastPathComponent().path)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(3)
                                .multilineTextAlignment(.leading)
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(.vertical, 2)
                    }
                }

                InspectorSection("Reading") {
                    InspectorSliderRow(title: "Width", value: $model.readingWidth, bounds: 520...1400, step: 20)
                    InspectorDivider()
                    InspectorSliderRow(title: "Text size", value: $model.textScale, bounds: 0.7...2, step: 0.05)
                }

                InspectorSection("Privacy") {
                    Text("Remote content is blocked. Folder access is read-only.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    InspectorDivider()
                    VStack(alignment: .leading, spacing: 10) {
                        Button("Choose Trusted Folder…") { model.authorizeFolder() }
                        Button("Revoke Folder Access", role: .destructive) { model.revokeFolderAccess() }
                            .disabled(model.folderFiles.isEmpty)
                    }
                    InspectorDivider()
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Trusted HTTPS host")
                            .font(.callout)
                        TextField("example.com", text: $trustedHost)
                            .textFieldStyle(.roundedBorder)
                        Button("Trust This Host") {
                            let host = URL(string: trustedHost.contains("://") ? trustedHost : "https://" + trustedHost)?.host ?? trustedHost
                            model.trustRemoteHost(host)
                            trustedHost = ""
                        }
                        .disabled(trustedHost.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }

                InspectorSection("Apple Intelligence") {
                    ReadingAssistantPanel(model: model)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 18)
        }
        .background(Color(nsColor: .controlBackgroundColor))
        .inspectorColumnWidth(min: 300, ideal: 350, max: 460)
    }

    private func exportHTML() {
        guard let html = model.result?.html else { return }
        let panel = NSSavePanel(); panel.allowedContentTypes = [.html]; panel.nameFieldStringValue = (model.fileURL?.deletingPathExtension().lastPathComponent ?? "Document") + ".html"
        if panel.runModal() == .OK, let url = panel.url { do { try html.write(to: url, atomically: true, encoding: .utf8) } catch { model.errorMessage = error.localizedDescription } }
    }

    private func exportPDF() {
        let panel = NSSavePanel(); panel.allowedContentTypes = [.pdf]; panel.nameFieldStringValue = (model.fileURL?.deletingPathExtension().lastPathComponent ?? "Document") + ".pdf"
        if panel.runModal() == .OK, let url = panel.url { model.commandCenter.send(.exportPDF(url)) }
    }

    private func revealAssistant() {
        showInspector = true
        model.isAssistantPresented = true
    }

    private func runAssistant(_ action: ReadingAction) {
        revealAssistant()
        model.runAssistant(action)
    }

    private func handleDocumentCommand(_ notification: Notification) {
        guard notification.name != .readingSettingsChanged else {
            model.reloadPreferences()
            return
        }
        guard hostWindow?.isKeyWindow == true else { return }
        guard let command = notification.object as? DocumentMenuCommand else { return }
        switch command {
        case .focusSearch:
            isSearchPresented = true
            model.sidebarMode = .search
            model.find()
        case .findNext:
            isSearchPresented = true
            model.findNext()
        case .findPrevious:
            isSearchPresented = true
            model.findPrevious()
        case .exportHTML: exportHTML()
        case .exportPDF: exportPDF()
        case .printDocument: model.commandCenter.send(.printDocument)
        case .openInEditor: model.openInEditor()
        case .chooseEditor: model.chooseEditorAndOpen()
        case .revealInFinder: model.revealInFinder()
        case .copyFilePath: model.copyPath()
        case .copyFileName: model.copyFileName()
        case .showFileInfo: showInspector = true
        case .closeCurrentTab: closeCurrentFileOrWindow()
        case .closeOtherTabs: model.closeOtherTabs()
        }
    }

    private func closeCurrentFileOrWindow() {
        if model.openFiles.count > 1 {
            model.closeCurrentTab()
        } else {
            hostWindow?.performClose(nil)
        }
    }

    @ViewBuilder private func fileContextMenu(url: URL, tab: DocumentViewModel.OpenMarkdownFile?) -> some View {
        Button("Open") { model.open(url) }
        Button("Open in Editor") { model.openInEditor(url) }
        Button("Choose Editor…") { model.chooseEditorAndOpen(url) }
        Divider()
        Button("Reveal in Finder") { model.revealInFinder(url) }
        Button("Copy Path") { model.copyPath(url) }
        Button("Copy File Name") { model.copyFileName(url) }
        Divider()
        Button("Show File Info") {
            model.open(url)
            showInspector = true
        }
        if let tab {
            Divider()
            Button("Close Tab") { model.closeOpenFile(tab) }
            Button("Close Other Tabs") { model.closeOtherTabs(keeping: tab) }
        }
    }

}

private struct InspectorSection<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.none)
                .padding(.horizontal, 2)
            VStack(alignment: .leading, spacing: 10) {
                content
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(nsColor: .textBackgroundColor).opacity(0.62), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(Color.primary.opacity(0.055))
            }
        }
    }
}

private struct InspectorMetricRow: View {
    let title: String
    let value: String

    init(_ title: String, value: String) {
        self.title = title
        self.value = value
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(title)
                .font(.callout)
            Spacer(minLength: 12)
            Text(value)
                .font(.callout)
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
        }
    }
}

private struct InspectorSliderRow: View {
    let title: String
    @Binding var value: Double
    let bounds: ClosedRange<Double>
    let step: Double

    var body: some View {
        HStack(spacing: 12) {
            Text(title)
                .font(.callout)
                .frame(width: 72, alignment: .leading)
            Slider(value: $value, in: bounds, step: step)
        }
    }
}

private struct InspectorDivider: View {
    var body: some View {
        Divider()
            .opacity(0.65)
    }
}

private struct FileRow: View {
    let info: DocumentViewModel.FileDisplayInfo
    let symbol: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text(info.title)
                    .lineLimit(1)
                if let subtitle = info.subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
    }
}

private struct ReadingAssistantPanel: View {
    @ObservedObject var model: DocumentViewModel

    private var canAsk: Bool {
        !model.assistantQuestion.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                AssistantActionButton(title: "Summary", symbol: "text.page") {
                    model.runAssistant(.summarize)
                }
                AssistantActionButton(title: "Actions", symbol: "checklist") {
                    model.runAssistant(.extractActions)
                }
            }

            VStack(alignment: .leading, spacing: 9) {
                Text("Ask about this document")
                    .font(.callout)
                TextField("Ask about this document", text: $model.assistantQuestion, axis: .vertical)
                    .textFieldStyle(.roundedBorder)
                    .lineLimit(2...4)
                    .frame(maxWidth: .infinity)
                    .onSubmit {
                        if canAsk { model.runAssistant(.askDocument) }
                    }
                Button {
                    model.runAssistant(.askDocument)
                } label: {
                    Label("Ask", systemImage: "arrow.up.circle.fill")
                }
                .disabled(!canAsk)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if model.isAssistantWorking {
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                    Text("Reading this document…")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            } else if model.assistantOutput.isEmpty {
                Label("Answers use local document context and stay on this Mac when Apple Intelligence is available.", systemImage: "sparkles")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                AssistantResponseCard(text: model.assistantOutput)
            }
        }
    }
}

private struct AssistantActionButton: View {
    let title: String
    let symbol: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .controlSize(.regular)
    }
}

private struct AssistantResponseCard: View {
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("Response", systemImage: "sparkles")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(text, forType: .string)
                } label: {
                    Image(systemName: "doc.on.doc")
                }
                .buttonStyle(.borderless)
                .help("Copy response")
            }
            Divider()
            MarkdownText(text)
                .font(.callout)
                .lineSpacing(3)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.primary.opacity(0.08))
        }
    }
}

private struct MarkdownText: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        if let attributed = try? AttributedString(markdown: text) {
            Text(attributed)
        } else {
            Text(text)
        }
    }
}

struct WindowConfigurator: NSViewRepresentable {
    let title: String
    let autosaveName: String
    var onWindowUpdate: (NSWindow) -> Void = { _ in }

    func makeNSView(context: Context) -> NSView { NSView(frame: .zero) }

    func updateNSView(_ view: NSView, context: Context) {
        DispatchQueue.main.async {
            guard let window = view.window else { return }
            window.title = title
            window.representedURL = nil
            _ = window.setFrameAutosaveName(NSWindow.FrameAutosaveName(autosaveName))
            onWindowUpdate(window)
        }
    }
}

private extension NavigationSplitViewVisibility {
    var isSidebarVisible: Bool {
        switch self {
        case .detailOnly: false
        default: true
        }
    }
}
