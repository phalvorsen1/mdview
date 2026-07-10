import AppKit
import Combine
import Foundation
import MDViewCore
import UniformTypeIdentifiers

@MainActor
final class DocumentViewModel: ObservableObject {
    struct OpenMarkdownFile: Identifiable, Hashable {
        let url: URL
        var id: URL { url }
        var title: String { url.lastPathComponent }
    }

    struct FileDisplayInfo {
        let url: URL
        let title: String
        let subtitle: String?
        let relativePath: String?
        let fullPath: String
        let size: String
        let modified: String
        let help: String
    }

    struct FindStatus: Equatable {
        var query = ""
        var current = 0
        var count = 0

        var displayText: String {
            guard !query.isEmpty else { return "" }
            guard count > 0 else { return "No results" }
            return "\(current) of \(count)"
        }
    }

    @Published private(set) var result: RenderResult?
    @Published private(set) var isRendering = false
    @Published var errorMessage: String?
    @Published var searchText = ""
    @Published var sidebarMode: SidebarMode {
        didSet { UserDefaults.standard.set(sidebarMode.rawValue, forKey: sidebarModeKey) }
    }
    @Published var folderFiles: [URL] = []
    @Published var folderSearchResults: [URL] = []
    @Published private(set) var openFiles: [OpenMarkdownFile] = []
    @Published private(set) var recentFiles: [OpenMarkdownFile] = []
    @Published private(set) var fileURL: URL?
    @Published private(set) var folderRootURL: URL?
    @Published private(set) var findStatus = FindStatus()
    @Published var assistantOutput = ""
    @Published var assistantQuestion = ""
    @Published var isAssistantPresented = false
    @Published var isAssistantWorking = false

    @Published var theme: ThemeID {
        didSet { UserDefaults.standard.set(theme.rawValue, forKey: "theme"); rerender() }
    }
    @Published var textScale: Double {
        didSet { UserDefaults.standard.set(textScale, forKey: "textScale"); rerender() }
    }
    @Published var readingWidth: Double {
        didSet { UserDefaults.standard.set(readingWidth, forKey: "readingWidth"); rerender() }
    }
    @Published var resourcePolicy: ResourcePolicy = .blocked { didSet { rerender() } }
    let commandCenter = WebCommandCenter()
    private(set) var source: String
    private let pipeline = RenderPipeline()
    private let assistant = SystemReadingAssistant()
    private let folderIndex = FolderSearchIndex()
    private var renderTask: Task<Void, Never>?
    private var watcher: FileWatcher?
    private let originalFileURL: URL?
    private let recentFilesKey = "recentMarkdownFiles"
    private let sidebarModeKey = "sidebarMode"
    private let trustedHostsKey = "trustedRemoteHosts"

    enum SidebarMode: String, CaseIterable, Identifiable {
        case outline, folder, search
        var id: String { rawValue }
        var label: String { rawValue.capitalized }
        var symbol: String { switch self { case .outline: "list.bullet.indent"; case .folder: "folder"; case .search: "magnifyingglass" } }
    }

    init(source: String, fileURL: URL?) {
        self.source = source
        self.fileURL = fileURL
        self.originalFileURL = fileURL
        self.theme = ThemeID(rawValue: UserDefaults.standard.string(forKey: "theme") ?? "") ?? .system
        self.textScale = UserDefaults.standard.object(forKey: "textScale") as? Double ?? 1
        self.readingWidth = UserDefaults.standard.object(forKey: "readingWidth") as? Double ?? 760
        self.sidebarMode = SidebarMode(rawValue: UserDefaults.standard.string(forKey: sidebarModeKey) ?? "") ?? .outline
        let persistedHosts = Set(UserDefaults.standard.stringArray(forKey: trustedHostsKey) ?? [])
        if !persistedHosts.isEmpty {
            self.resourcePolicy = .trustedHosts(persistedHosts)
        }
        restoreRecentFiles()
        if let fileURL {
            addOpenFile(fileURL)
            rememberRecent(fileURL)
            watch(fileURL)
        }
        rerender()
    }

    func update(source: String) {
        guard fileURL == originalFileURL else { return }
        guard source != self.source else { return }
        self.source = source
        rerender()
    }

    func reloadPreferences() {
        theme = ThemeID(rawValue: UserDefaults.standard.string(forKey: "theme") ?? "") ?? .system
        textScale = UserDefaults.standard.object(forKey: "textScale") as? Double ?? 1
        readingWidth = UserDefaults.standard.object(forKey: "readingWidth") as? Double ?? 760
        rerender()
    }

    func rerender() {
        renderTask?.cancel()
        isRendering = true
        let customCSS = UserDefaults.standard.string(forKey: "customCSS")
        let request = RenderRequest(source: source, baseURL: fileURL?.deletingLastPathComponent(), theme: theme, resourcePolicy: resourcePolicy, textScale: textScale, readingWidth: readingWidth, customCSS: customCSS)
        renderTask = Task { [weak self] in
            do {
                let value = try await self?.pipeline.render(request)
                guard !Task.isCancelled else { return }
                self?.result = value
                self?.isRendering = false
            } catch is CancellationError {
            } catch {
                self?.errorMessage = error.localizedDescription
                self?.isRendering = false
            }
        }
    }

    func reloadFromDisk() {
        guard let fileURL else { return }
        Task.detached(priority: .userInitiated) { [weak self] in
            guard let data = try? Data(contentsOf: fileURL), let value = String(data: data, encoding: .utf8) else { return }
            await MainActor.run {
                guard self?.fileURL == fileURL else { return }
                self?.source = value
                self?.rerender()
            }
        }
    }

    func authorizeFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true; panel.canChooseFiles = false; panel.allowsMultipleSelection = false
        panel.directoryURL = fileURL?.deletingLastPathComponent()
        panel.message = "Choose a folder to browse Markdown and allow local images."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        resourcePolicy = .trustedFolder(url)
        loadFolder(url)
        if let bookmark = try? url.bookmarkData(options: [.withSecurityScope, .securityScopeAllowOnlyReadAccess], includingResourceValuesForKeys: nil, relativeTo: nil) {
            UserDefaults.standard.set(bookmark, forKey: "folderBookmark")
        }
    }

    func restoreFolderAccess() {
        guard let data = UserDefaults.standard.data(forKey: "folderBookmark") else { return }
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: data, options: .withSecurityScope, relativeTo: nil, bookmarkDataIsStale: &stale), url.startAccessingSecurityScopedResource() else { return }
        resourcePolicy = .trustedFolder(url); loadFolder(url)
    }

    func revokeFolderAccess() {
        if case let .trustedFolder(url) = resourcePolicy { url.stopAccessingSecurityScopedResource() }
        resourcePolicy = .blocked
        folderRootURL = nil
        folderFiles = []; folderSearchResults = []
        UserDefaults.standard.removeObject(forKey: "folderBookmark")
        Task { await folderIndex.removeAllData() }
    }

    func loadFolder(_ url: URL) {
        folderRootURL = url.standardizedFileURL
        Task.detached(priority: .utility) { [weak self] in
            let keys: [URLResourceKey] = [.isRegularFileKey, .isHiddenKey]
            let values = (FileManager.default.enumerator(at: url, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles, .skipsPackageDescendants])?.allObjects as? [URL] ?? [])
                .filter { ["md", "markdown", "mdown", "mkd", "mkdn", "mdwn"].contains($0.pathExtension.lowercased()) }
                .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
            await self?.folderIndex.rebuild(with: values)
            await MainActor.run { self?.folderFiles = values; self?.folderSearchResults = values }
        }
    }

    func searchFolder(_ query: String) {
        guard !query.isEmpty else { folderSearchResults = folderFiles; return }
        Task { [weak self, folderFiles] in
            guard let self else { return }
            let indexed = await folderIndex.search(query)
            let nameMatches = folderFiles.filter { $0.lastPathComponent.localizedCaseInsensitiveContains(query) }
            var seen: Set<URL> = []
            let matches = (nameMatches + indexed).filter { seen.insert($0).inserted }
            await MainActor.run { self.folderSearchResults = matches }
        }
    }

    func open(_ url: URL) { openInWorkspace(url) }

    func selectOpenFile(_ tab: OpenMarkdownFile) { openInWorkspace(tab.url) }

    func closeOpenFile(_ tab: OpenMarkdownFile) {
        guard let index = openFiles.firstIndex(of: tab) else { return }
        let wasSelected = tab.url == fileURL
        openFiles.remove(at: index)
        guard wasSelected else { return }
        if let replacement = openFiles[safe: min(index, openFiles.count - 1)] ?? openFiles.last {
            openInWorkspace(replacement.url, addToTabs: false)
        }
    }

    func closeCurrentTab() {
        guard let fileURL, let tab = openFiles.first(where: { $0.url == fileURL }) else { return }
        closeOpenFile(tab)
    }

    func closeOtherTabs(keeping tab: OpenMarkdownFile? = nil) {
        let keptURL = tab?.url ?? fileURL
        guard let keptURL else { return }
        openFiles = openFiles.filter { $0.url == keptURL }
    }

    func openRecentFile(_ tab: OpenMarkdownFile) { openInWorkspace(tab.url) }

    func revealInFinder(_ url: URL? = nil) {
        guard let target = url ?? fileURL else { return }
        NSWorkspace.shared.activateFileViewerSelecting([target])
    }

    func openInEditor(_ url: URL? = nil) {
        guard let fileURL = url ?? fileURL else { return }
        if let editorURL = storedEditorApplicationURL() {
            NSWorkspace.shared.open([fileURL], withApplicationAt: editorURL, configuration: .init()) { [weak self] _, error in
                if let error { Task { @MainActor in self?.errorMessage = error.localizedDescription } }
            }
        } else {
            chooseEditorAndOpen(fileURL)
        }
    }

    func chooseEditorAndOpen(_ url: URL? = nil) {
        guard let fileURL = url ?? fileURL else { return }
        let panel = NSOpenPanel()
        panel.title = "Choose Markdown Editor"
        panel.message = "Choose the app MDView should use when you want to edit this Markdown file."
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.applicationBundle]
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let appURL = panel.url else { return }
        UserDefaults.standard.set(appURL.path, forKey: "editorApplicationPath")
        NSWorkspace.shared.open([fileURL], withApplicationAt: appURL, configuration: .init()) { [weak self] _, error in
            if let error { Task { @MainActor in self?.errorMessage = error.localizedDescription } }
        }
    }

    func scroll(to id: String) { commandCenter.send(.scrollTo(id)) }
    func find() { commandCenter.send(.find(searchText)) }
    func findNext() { commandCenter.send(.findNext) }
    func findPrevious() { commandCenter.send(.findPrevious) }
    func updateFindStatus(query: String, current: Int, count: Int) {
        findStatus = FindStatus(query: query, current: current, count: count)
    }
    func zoom(by amount: Double) { textScale = min(3, max(0.5, textScale + amount)) }

    func copyPath(_ url: URL? = nil) {
        guard let target = url ?? fileURL else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(target.path, forType: .string)
    }

    func copyFileName(_ url: URL? = nil) {
        guard let target = url ?? fileURL else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(target.lastPathComponent, forType: .string)
    }

    func fileInfo(for url: URL, among urls: [URL]) -> FileDisplayInfo {
        let standardized = url.standardizedFileURL
        let duplicateName = urls.filter { $0.lastPathComponent == standardized.lastPathComponent }.count > 1
        let subtitle = duplicateName ? distinguishingPath(for: standardized, among: urls) : relativeParentPath(for: standardized)
        let metadata = fileMetadata(for: standardized)
        return FileDisplayInfo(
            url: standardized,
            title: standardized.lastPathComponent,
            subtitle: subtitle,
            relativePath: relativeParentPath(for: standardized),
            fullPath: standardized.path,
            size: metadata.size,
            modified: metadata.modified,
            help: "\(standardized.lastPathComponent)\n\(standardized.path)\n\(metadata.size) · Modified \(metadata.modified)"
        )
    }

    func trustRemoteHost(_ host: String) {
        var hosts = Set(UserDefaults.standard.stringArray(forKey: trustedHostsKey) ?? [])
        if case let .trustedHosts(current) = resourcePolicy { hosts = current }
        hosts.insert(host.lowercased()); resourcePolicy = .trustedHosts(hosts)
        UserDefaults.standard.set(hosts.sorted(), forKey: trustedHostsKey)
    }

    func runAssistant(_ action: ReadingAction, selection: String? = nil) {
        isAssistantPresented = true; isAssistantWorking = true; assistantOutput = ""
        Task { [weak self] in
            guard let self else { return }
            do { assistantOutput = try await assistant.respond(action: action, document: source, selection: selection, question: assistantQuestion) }
            catch { assistantOutput = error.localizedDescription }
            isAssistantWorking = false
        }
    }

    private func openInWorkspace(_ url: URL, addToTabs: Bool = true) {
        let standardized = url.standardizedFileURL
        guard ["md", "markdown", "mdown", "mkd", "mkdn", "mdwn"].contains(standardized.pathExtension.lowercased()) else {
            NSWorkspace.shared.open(standardized)
            return
        }
        if standardized == fileURL { return }
        isRendering = true
        Task.detached(priority: .userInitiated) { [weak self] in
            do {
                let data = try Data(contentsOf: standardized)
                let value = String(data: data, encoding: .utf8)
                    ?? String(data: data, encoding: .utf16)
                    ?? String(data: data, encoding: .isoLatin1)
                guard let value else { throw RenderError.invalidEncoding }
                await MainActor.run { self?.display(source: value, fileURL: standardized, addToTabs: addToTabs) }
            } catch {
                await MainActor.run {
                    self?.errorMessage = error.localizedDescription
                    self?.isRendering = false
                }
            }
        }
    }

    private func display(source: String, fileURL: URL, addToTabs: Bool) {
        self.source = source
        self.fileURL = fileURL
        if addToTabs { addOpenFile(fileURL) }
        rememberRecent(fileURL)
        watch(fileURL)
        searchText = ""
        rerender()
    }

    private func addOpenFile(_ url: URL) {
        let file = OpenMarkdownFile(url: url.standardizedFileURL)
        if !openFiles.contains(file) { openFiles.append(file) }
    }

    private func rememberRecent(_ url: URL) {
        let file = OpenMarkdownFile(url: url.standardizedFileURL)
        recentFiles.removeAll { $0 == file }
        recentFiles.insert(file, at: 0)
        recentFiles = Array(recentFiles.prefix(12))
        UserDefaults.standard.set(recentFiles.map(\.url.path), forKey: recentFilesKey)
    }

    private func restoreRecentFiles() {
        let paths = UserDefaults.standard.stringArray(forKey: recentFilesKey) ?? []
        recentFiles = paths
            .map { URL(fileURLWithPath: $0).standardizedFileURL }
            .filter { FileManager.default.fileExists(atPath: $0.path) }
            .map(OpenMarkdownFile.init(url:))
    }

    private func watch(_ url: URL) {
        watcher = FileWatcher(url: url) { [weak self] in Task { @MainActor in self?.reloadFromDisk() } }
    }

    private func storedEditorApplicationURL() -> URL? {
        guard let path = UserDefaults.standard.string(forKey: "editorApplicationPath") else { return nil }
        let url = URL(fileURLWithPath: path)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    private func relativeParentPath(for url: URL) -> String? {
        let parent = url.deletingLastPathComponent().standardizedFileURL
        let root = folderRootURL ?? fileURL?.deletingLastPathComponent().standardizedFileURL
        guard let root else { return parent.lastPathComponent.isEmpty ? nil : parent.lastPathComponent }
        let relative = parent.relativePath(from: root)
        return relative.isEmpty ? nil : relative
    }

    private func distinguishingPath(for url: URL, among urls: [URL]) -> String {
        let root = folderRootURL ?? commonParent(for: urls)
        let parent = url.deletingLastPathComponent().standardizedFileURL
        let relative = parent.relativePath(from: root)
        if !relative.isEmpty { return relative }
        return parent.lastPathComponent.isEmpty ? parent.path : parent.lastPathComponent
    }

    private func commonParent(for urls: [URL]) -> URL {
        let parentComponents = urls.map { $0.deletingLastPathComponent().standardizedFileURL.pathComponents }
        guard var prefix = parentComponents.first else { return URL(fileURLWithPath: "/") }
        for components in parentComponents.dropFirst() {
            prefix = Array(zip(prefix, components).prefix { $0 == $1 }.map(\.0))
        }
        return URL(fileURLWithPath: NSString.path(withComponents: prefix.isEmpty ? ["/"] : prefix), isDirectory: true)
    }

    private func fileMetadata(for url: URL) -> (size: String, modified: String) {
        let values = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        let size = values?.fileSize.map { ByteCountFormatter.string(fromByteCount: Int64($0), countStyle: .file) } ?? "Unknown size"
        let modified = values?.contentModificationDate.map(Self.dateFormatter.string(from:)) ?? "Unknown modified date"
        return (size, modified)
    }

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()
}

private extension URL {
    func relativePath(from root: URL) -> String {
        let rootComponents = root.standardizedFileURL.pathComponents
        let components = standardizedFileURL.pathComponents
        guard components.starts(with: rootComponents) else { return path }
        let remaining = components.dropFirst(rootComponents.count)
        return remaining.joined(separator: "/")
    }
}

private extension Array {
    subscript(safe index: Index) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}

final class FileWatcher: @unchecked Sendable {
    private let descriptor: Int32
    private let source: DispatchSourceFileSystemObject

    init?(url: URL, onChange: @escaping @Sendable () -> Void) {
        descriptor = open(url.path, O_EVTONLY)
        guard descriptor >= 0 else { return nil }
        source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: descriptor, eventMask: [.write, .rename, .delete], queue: DispatchQueue.global(qos: .userInitiated))
        source.setEventHandler {
            DispatchQueue.global().asyncAfter(deadline: .now() + .milliseconds(90), execute: onChange)
        }
        source.setCancelHandler { [descriptor] in close(descriptor) }
        source.resume()
    }

    deinit { source.cancel() }
}
