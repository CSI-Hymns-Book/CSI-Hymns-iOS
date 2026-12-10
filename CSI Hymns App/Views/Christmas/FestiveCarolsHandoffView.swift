import SwiftUI

/// A song opened straight from a shared link.
private struct CarolSongRoute: Hashable {
    let songId: UUID
}

/// The Carols book opened from outside: by a partner app (YKC One), showing the church list or the
/// default church, or by a shared link, showing that church or song. Back returns up a level; the
/// close button leaves.
struct FestiveCarolsHandoffView: View {
    let onClose: () -> Void
    @State private var path = NavigationPath()
    @State private var service = ChristmasCarolsService.shared
    private let handoff = CarolHandoff.shared
    private let store = CarolReaderStore.shared
    private let shareHandoff = CarolShareHandoff.shared
    @State private var toastMessage: String?

    var body: some View {
        NavigationStack(path: $path) {
            ChristmasCarolsListView(onClose: onClose)
                .navigationDestination(for: UUID.self) { id in
                    if let church = service.churches.first(where: { $0.id == id }) { ChurchDetailView(church: church) }
                }
                .navigationDestination(for: CarolSongRoute.self) { route in
                    if let song = service.songs.first(where: { $0.id == route.songId }) {
                        CarolReaderView(songs: service.songs(for: song.churchId), startId: song.id,
                                        churchName: service.church(byId: song.churchId)?.name ?? "")
                    }
                }
        }
        .tint(FestivePalette.night.gold)
        .task(id: "\(handoff.openRequest)-\(service.churches.count)-\(service.isLoading)-\(store.defaultChurchId ?? "")") {
            guard handoff.selectionPending else { return }
            if service.churches.isEmpty && service.isLoading { return } // wait for the list to load
            path = NavigationPath()
            if let id = store.defaultChurchId, let church = service.churches.first(where: { $0.id.uuidString == id }) {
                path.append(church.id)
            }
            handoff.selectionPending = false
        }
        .task(id: shareHandoff.openRequest) { await openSharedCarol() }
        .appToast(message: $toastMessage, isError: true)
    }

    /// Shows what a shared link points at, fetching first if it is newer than the saved carols.
    private func openSharedCarol() async {
        guard let target = shareHandoff.pending else { return }
        handoff.selectionPending = false // the link decides where to go, not the default church
        if !target.isIn(churches: service.churches, songs: service.songs) {
            do {
                try await service.fetchParishCarols(forceGitHub: true)
            } catch {
                print("FestiveCarolsHandoffView: could not refresh for a shared link: \(error)")
            }
        }
        if Task.isCancelled { return }
        let found = target.resolve(churches: service.churches, songs: service.songs)
        var newPath = NavigationPath()
        if let churchId = found.churchId { newPath.append(churchId) }
        if let songId = found.songId { newPath.append(CarolSongRoute(songId: songId)) }
        path = newPath
        if !target.isIn(churches: service.churches, songs: service.songs) {
            toastMessage = "Couldn't find that carol. Check your connection and scan again."
        }
        shareHandoff.handled()
    }
}
