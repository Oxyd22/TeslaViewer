import Foundation

/// Merkt sich den geöffneten Ordner über Neustarts (Security-Scoped Bookmark) und hält den Sandbox-Zugriff.
/// Der Zugriff muss bestehen bleiben, solange Videos aus dem Ordner laufen.
final class FolderStore {
    enum Restored: Equatable {
        case none
        case folder(URL)
        /// Lesezeichen vorhanden, Ordner aber nicht auffindbar, etwa weil das Laufwerk fehlt.
        case unavailable
    }

    static let bookmarkKey = "TeslaCamFolderBookmark"

    private let defaults: UserDefaults
    private var accessedURL: URL?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    isolated deinit { accessedURL?.stopAccessingSecurityScopedResource() }

    func restore() -> Restored {
        guard let data = defaults.data(forKey: Self.bookmarkKey) else { return .none }
        var isStale = false
        guard let url = try? URL(
            resolvingBookmarkData: data, options: .withSecurityScope, relativeTo: nil, bookmarkDataIsStale: &isStale
        ) else { return .unavailable }
        access(url)
        if isStale { remember(url) }
        return .folder(url)
    }

    func open(_ url: URL) {
        access(url)
        remember(url)
    }

    private func access(_ url: URL) {
        accessedURL?.stopAccessingSecurityScopedResource()
        accessedURL = url.startAccessingSecurityScopedResource() ? url : nil
    }

    private func remember(_ url: URL) {
        guard let data = try? url.bookmarkData(options: [.withSecurityScope, .securityScopeAllowOnlyReadAccess])
        else { return }
        defaults.set(data, forKey: Self.bookmarkKey)
    }
}
