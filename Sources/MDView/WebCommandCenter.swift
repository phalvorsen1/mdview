import Foundation

enum WebCommand: Equatable {
    case scrollTo(String), find(String), findNext, findPrevious, printDocument, exportPDF(URL), requestSelection(UUID)
}

@MainActor
final class WebCommandCenter: ObservableObject {
    @Published private(set) var command: WebCommand?
    @Published private(set) var serial = 0
    func send(_ command: WebCommand) { self.command = command; serial += 1 }
}
