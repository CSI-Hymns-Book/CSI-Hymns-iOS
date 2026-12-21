import SwiftUI

enum ChurchContentTab: String, CaseIterable, Identifiable {
    case songs = "Songs"
    case pdfs = "PDFs"
    var id: String { rawValue }
}

/// Church hub — browse/add songs (lyrics) or PDFs separately.
public struct ChurchDetailView: View {
    let church: CarolChurch
    
    @State private var service = ChristmasCarolsService.shared
    @State private var selectedTab: ChurchContentTab = .songs
    @State private var isShowingAddSong = false
    @State private var isShowingAddPdf = false
    @State private var isShowingDeleteConfirm = false
    @State private var toastMessage: String?
    @State private var selectedPdf: CarolPdf?
    @State private var songPendingDelete: CarolSong?
    @State private var pdfPendingDelete: CarolPdf?
    @State private var songPendingEdit: CarolSong?
    @State private var sharing: CarolShare?
    @State private var isSearching = false
    @State private var searchText = ""
    @State private var carolSearch = CarolSearchCache()
    @FocusState private var searchFocused: Bool
    
    public init(church: CarolChurch) {
        self.church = church
    }
    
    private var churchSongs: [CarolSong] { service.songs(for: church.id) }
    /// The songs after the search box, matching English and Kannada alike, best match first.
    private var visibleSongs: [CarolSong] { carolSearch.search(churchSongs, query: searchText) ?? churchSongs }
    private var churchPdfs: [CarolPdf] { service.pdfs(for: church.id) }
    private var legacyItems: [ChristmasCarol] { service.legacyCarols(forChurchName: church.name) }
    
    public var body: some View {
        FestivePaletteProvider { festiveBody }
    }

    @Environment(\.festivePalette) private var palette

    private var festiveBody: some View {
        ZStack {
            LinearGradient(colors: FestivePalette.night.screenGradient, startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
            
            VStack(spacing: 0) {
                HStack { ReturnToCallerChip(); Spacer() }.padding(.horizontal, 16).padding(.top, 4)
                Picker("Content", selection: $selectedTab) {
                    ForEach(ChurchContentTab.allCases) { tab in
                        Text(tab.rawValue).tag(tab)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                
                if selectedTab == .songs {
                    songsContent
                } else {
                    pdfsContent
                }
            }
        }
        .navigationTitle(church.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            if selectedTab == .songs && !churchSongs.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { toggleSearch() } label: {
                        Image(systemName: isSearching ? "magnifyingglass.circle.fill" : "magnifyingglass").foregroundStyle(.white)
                    }
                    .accessibilityLabel(isSearching ? "Close search" : "Search songs")
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    sharing = CarolShare(title: church.name, subtitle: "Christmas Carols",
                                         url: CarolShareLink.webURL(churchId: church.id))
                } label: {
                    Image(systemName: "qrcode").foregroundStyle(.white)
                }
                .accessibilityLabel("Share this church with a QR code")
            }
            // Each menu only exists when it has something in it: an empty menu ignores taps.
            if SupabaseService.instance.isAuthenticated {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button { isShowingAddSong = true } label: { Label("Add Song (Lyrics)", systemImage: "text.alignleft") }
                        Button { isShowingAddPdf = true } label: { Label("Add PDF Sheet", systemImage: "doc.richtext") }
                    } label: {
                        Image(systemName: "plus.circle").foregroundStyle(.white)
                    }
                    .accessibilityLabel("Add a song or PDF")
                }
            }
            if service.canDeleteChurch(church) {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button(role: .destructive) { isShowingDeleteConfirm = true } label: { Label("Delete church", systemImage: "trash") }
                    } label: {
                        Image(systemName: "ellipsis.circle").foregroundStyle(.white)
                    }
                    .accessibilityLabel("Church options")
                }
            }
        }
        .sheet(item: $sharing) { CarolShareSheet(share: $0) }
        .sheet(isPresented: $isShowingAddSong) {
            AddCarolSongFormView(church: church)
        }
        .sheet(item: $songPendingEdit) { song in
            AddCarolSongFormView(church: church, editing: song)
        }
        .sheet(isPresented: $isShowingAddPdf) {
            AddCarolPdfFormView(church: church)
        }
        .sheet(item: $selectedPdf) { pdf in
            NavigationStack {
                PDFDocumentReaderView(documentUrlString: pdf.pdfUrl, documentTitle: pdf.title)
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) {
                            Button("Done") { selectedPdf = nil }.foregroundStyle(.white)
                        }
                    }
            }
        }
        .festiveAlert("Delete Church?", isPresented: $isShowingDeleteConfirm,
                      message: "This removes the church and all songs and PDFs inside it. Only the person who added the church, or an admin, can do this.",
                      buttons: [.cancel(), .destructive("Delete") {
                          Task {
                              do {
                                  try await service.deleteChurch(id: church.id)
                                  toastMessage = "Church deleted."
                              } catch {
                                  toastMessage = error.localizedDescription
                              }
                          }
                      }])
        // Songs and PDFs ask first, like deleting a church does.
        .festiveAlert("Delete song?", isPresented: Binding(get: { songPendingDelete != nil }, set: { if !$0 { songPendingDelete = nil } }),
                      message: "Remove \(songPendingDelete?.title ?? "this song")? This cannot be undone.",
                      buttons: [.cancel(), .destructive("Delete") { [song = songPendingDelete] in
                          // The song is captured now: the alert clears `songPendingDelete` as it closes.
                          guard let song else { return }
                          Task {
                              do { try await service.deleteSong(id: song.id) }
                              catch { toastMessage = error.localizedDescription }
                          }
                      }])
        .festiveAlert("Delete PDF?", isPresented: Binding(get: { pdfPendingDelete != nil }, set: { if !$0 { pdfPendingDelete = nil } }),
                      message: "Remove \(pdfPendingDelete?.title ?? "this PDF")? This cannot be undone.",
                      buttons: [.cancel(), .destructive("Delete") { [pdf = pdfPendingDelete] in
                          guard let pdf else { return }
                          Task {
                              do { try await service.deletePdf(id: pdf.id) }
                              catch { toastMessage = error.localizedDescription }
                          }
                      }])
        .appToast(message: $toastMessage, isError: toastMessage?.contains("only") == true || toastMessage?.contains("Couldn't") == true)
    }
    
    private func toggleSearch() {
        withAnimation(.easeInOut(duration: 0.2)) { isSearching.toggle() }
        if isSearching { searchFocused = true } else { searchText = ""; searchFocused = false }
    }

    private var songSearchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundStyle(palette.gold)
            TextField("Search songs in English or ಕನ್ನಡ", text: $searchText)
                .foregroundStyle(palette.ink).textInputAutocapitalization(.never).autocorrectionDisabled()
                .focused($searchFocused).submitLabel(.search)
            if !searchText.isEmpty {
                Button { searchText = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(palette.inkMuted) }
                    .accessibilityLabel("Clear search")
            }
            VoiceSearchButton(text: $searchText, tint: palette.gold)
        }
        .padding(.horizontal, 14).padding(.vertical, 11)
        .festiveGlass(cornerRadius: 26, high: true)
        .padding(.horizontal, 16).padding(.bottom, 6)
        .transition(.move(edge: .top).combined(with: .opacity))
    }

    private var songsContent: some View {
        Group {
            if churchSongs.isEmpty && legacyItems.filter({ $0.hasLyrics }).isEmpty {
                emptyState(message: "No songs yet.", actionTitle: "Add Song") {
                    if SupabaseService.instance.isAuthenticated { isShowingAddSong = true }
                }
            } else {
                VStack(spacing: 0) {
                    if isSearching { songSearchBar }
                    let legacy = legacyItems.filter { $0.hasLyrics && !$0.hasPdf && CarolSearch.matches(text: $0.title, query: searchText) }
                    if visibleSongs.isEmpty && legacy.isEmpty {
                        Text("No songs match “\(searchText)”.")
                            .font(.system(size: 15)).foregroundStyle(palette.inkMuted)
                            .frame(maxWidth: .infinity).padding(.top, 48)
                        Spacer()
                    } else {
                        ScrollView {
                            LazyVStack(spacing: 0) {
                                ForEach(visibleSongs) { song in
                                    songRow(song)
                                }
                                ForEach(legacy) { legacy in
                                    NavigationLink(destination: CarolDetailView(carol: legacy)) {
                                        legacySongRow(legacy)
                                    }
                                    .buttonStyle(FestivePressStyle())
                                }
                            }
                            .padding(.horizontal, 16)
                            .padding(.bottom, 24)
                        }
                        .scrollDismissesKeyboard(.interactively)
                    }
                }
            }
        }
    }
    
    private var pdfsContent: some View {
        Group {
            if churchPdfs.isEmpty && legacyItems.filter(\.hasPdf).isEmpty {
                emptyState(message: "No PDF sheets yet.", actionTitle: "Add PDF") {
                    if SupabaseService.instance.isAuthenticated { isShowingAddPdf = true }
                }
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(churchPdfs) { pdf in
                            pdfRow(pdf)
                        }
                        ForEach(legacyItems.filter(\.hasPdf)) { legacy in
                            if let url = legacy.pdfUrl {
                                Button {
                                    selectedPdf = CarolPdf(
                                        id: UUID(uuidString: legacy.id) ?? UUID(),
                                        churchId: church.id,
                                        title: legacy.title,
                                        songNumber: legacy.songNumber,
                                        pdfUrl: url,
                                        createdByUserId: UUID(uuidString: legacy.createdByUserId ?? "") ?? UUID()
                                    )
                                } label: {
                                    legacyPdfRow(legacy)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 24)
                }
            }
        }
    }
    
    private func songRow(_ song: CarolSong) -> some View {
        let isFavourite = CarolReaderStore.shared.favourites.contains(song.id.uuidString)
        let canEdit = service.canEditSong(song), canDelete = service.canDeleteSong(song)
        let hasMenu = canEdit || canDelete
        return ZStack(alignment: .trailing) {
            NavigationLink(destination: CarolReaderView(songs: churchSongs, startId: song.id, churchName: church.name)) {
                FestiveSongRow(label: song.songNumber.map { "No. \($0)" } ?? "Carol", title: song.title,
                               subtitle: song.scale.isEmpty ? nil : "Scale: \(song.scale)", badgeBackground: palette.pineBackground) {
                    FestiveCarolBadge()
                } trailing: {
                    if isFavourite { Image(systemName: "star.fill").font(.system(size: 14)).foregroundStyle(palette.gold) }
                    if hasMenu {
                        Color.clear.frame(width: 34, height: 1)   // room for the menu button on top
                    } else {
                        Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(palette.gold.opacity(0.8))
                    }
                }
            }
            .buttonStyle(FestivePressStyle())
            if hasMenu {
                overflowMenu(label: song.title, canEdit: canEdit, onEdit: { songPendingEdit = song },
                             canDelete: canDelete, onDelete: { songPendingDelete = song })
            }
        }
        .contextMenu {
            if canEdit { Button { songPendingEdit = song } label: { Label("Edit song", systemImage: "pencil") } }
            if canDelete { Button(role: .destructive) { songPendingDelete = song } label: { Label("Delete song", systemImage: "trash") } }
        }
    }

    /// The three-dot menu at the end of a row. Edit and Delete live here, never as a bare button.
    private func overflowMenu(label: String, canEdit: Bool, onEdit: @escaping () -> Void,
                              canDelete: Bool, onDelete: @escaping () -> Void) -> some View {
        Menu {
            if canEdit { Button { onEdit() } label: { Label("Edit", systemImage: "pencil") } }
            if canDelete { Button(role: .destructive) { onDelete() } label: { Label("Delete", systemImage: "trash") } }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 16, weight: .bold)).foregroundStyle(palette.inkMuted)
                .frame(width: 40, height: 40).contentShape(Rectangle())
        }
        .padding(.trailing, 24)
        .accessibilityLabel("More options for \(label)")
    }

    private func pdfRow(_ pdf: CarolPdf) -> some View {
        let canDelete = service.canDeletePdf(pdf)
        return ZStack(alignment: .trailing) {
            Button { selectedPdf = pdf } label: {
                FestiveSongRow(label: pdf.songNumber.map { "No. \($0)" } ?? "Sheet music", title: pdf.title,
                               subtitle: "Tap to open PDF", badgeBackground: palette.emberBackground) {
                    Image(systemName: "doc.richtext.fill").foregroundStyle(palette.ember)
                } trailing: {
                    if canDelete {
                        Color.clear.frame(width: 34, height: 1)
                    } else {
                        Image(systemName: "arrow.up.right.square").foregroundStyle(palette.gold.opacity(0.8))
                    }
                }
            }
            .buttonStyle(FestivePressStyle())
            if canDelete {
                overflowMenu(label: pdf.title, canEdit: false, onEdit: {}, canDelete: true, onDelete: { pdfPendingDelete = pdf })
            }
        }
        .contextMenu {
            if canDelete { Button(role: .destructive) { pdfPendingDelete = pdf } label: { Label("Delete PDF", systemImage: "trash") } }
        }
    }
    
    private func legacySongRow(_ carol: ChristmasCarol) -> some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.1)).frame(width: 46, height: 46)
                FestiveCarolBadge(size: 32)
            }
            VStack(alignment: .leading) {
                Text(carol.title).font(.system(size: 16, weight: .semibold)).foregroundStyle(.white)
                Text("Legacy").font(.caption).foregroundStyle(.white.opacity(0.5))
            }
            Spacer()
            Image(systemName: "chevron.right").foregroundStyle(.white.opacity(0.35))
        }
        .padding(14)
        .background(Color.white.opacity(0.07))
        .cornerRadius(14)
    }
    
    private func legacyPdfRow(_ carol: ChristmasCarol) -> some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 12).fill(Color(hex: "FFB347").opacity(0.25)).frame(width: 46, height: 46)
                Image(systemName: "doc.richtext.fill").foregroundStyle(Color(hex: "FFB347"))
            }
            VStack(alignment: .leading) {
                Text(carol.title).font(.system(size: 16, weight: .semibold)).foregroundStyle(.white)
                Text("Legacy PDF").font(.caption).foregroundStyle(.white.opacity(0.5))
            }
            Spacer()
        }
        .padding(14)
        .background(Color.white.opacity(0.07))
        .cornerRadius(14)
    }
    
    private func emptyState(message: String, actionTitle: String, action: @escaping () -> Void) -> some View {
        VStack(spacing: 14) {
            Spacer()
            Text(message).foregroundStyle(.white.opacity(0.7))
            Button(actionTitle, action: action)
                .buttonStyle(.borderedProminent)
                .tint(Color(hex: "B22222"))
            Spacer()
        }
    }
}
