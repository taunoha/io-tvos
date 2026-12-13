import SwiftUI

private struct ProgrammeRowKey: Hashable, Identifiable {
    let programme: Programme

    init(_ programme: Programme) { self.programme = programme }

    var id: Self { self }

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.programme.id == rhs.programme.id && lhs.programme.source == rhs.programme.source
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(programme.id)
        hasher.combine(programme.source)
    }
}

struct ProgrammeRow: View {
    let title: String
    let items: [Programme]
    var usesPortraitCards = false
    var allowsRemovingProgress = false
    var wrapsCards = false
    var showsSeriesTitle = true
    var seriesTitle: String? = nil
    var isLoading = false
    var restoredFocusID: Int? = nil
    var openProgramme: ((Programme) -> Void)? = nil
    var playEpisode: ((Programme) -> Void)? = nil
    var removeFavorite: ((Programme) -> Void)? = nil
    var showAll: (() -> Void)? = nil
    @Environment(WatchHistory.self) private var history
    @State private var columnCount = 1
    @FocusState private var focusedProgramme: ProgrammeRowKey?

    private func removeProgress(for id: Int) {
        let remaining = items.filter { $0.id != id }
        let index = items.firstIndex { $0.id == id } ?? 0
        let next = remaining.dropFirst(index).first ?? remaining.last
        history.remove(id)
        focusedProgramme = next.map(ProgrammeRowKey.init)
    }

    var body: some View {
        let progressIDs = Set(history.records.lazy.filter { $0.isInProgress }.map(\.id))
        let reservesProgressSpace = !progressIDs.isEmpty && items.contains { progressIDs.contains($0.id) }

        VStack(alignment: .leading, spacing: IoDesign.sectionHeadingGap) {
            Text(title)
                .font(IoDesign.sectionTitle)
                .padding(.horizontal, IoDesign.contentInset)
                .accessibilityValue(isLoading ? String(localized: "catalogue.shelf.loading") : "")
            if wrapsCards {
                wrappedRows(reservesProgressSpace: reservesProgressSpace)
            } else {
                ScrollView(.horizontal) {
                    LazyHStack(alignment: .top, spacing: IoDesign.cardGap) {
                        if isLoading {
                            ForEach(0..<4) { _ in ProgrammeCardSkeleton() }
                        } else {
                            cards(items[...], reservesProgressSpace: reservesProgressSpace)
                            if let showAll {
                                showAllCard(action: showAll)
                            }
                        }
                    }
                    .padding(.horizontal, IoDesign.contentInset)
                    .padding(.vertical, IoDesign.focusRoom)
                }
                // Focused tvOS cards cast shadows beyond the shelf bounds.
                .scrollClipDisabled()
                .id(isLoading)
                .ioFullWidthFocusSection()
            }
        }
        .onChange(of: restoredFocusID) { _, id in
            focusedProgramme = items.first { $0.id == id }.map(ProgrammeRowKey.init)
        }
    }

    private func showAllCard(action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: IoDesign.Space.medium) {
                Image(systemName: "arrow.right")
                    .font(IoDesign.body.weight(.semibold))
                    .foregroundStyle(.black)
                    .frame(width: 68, height: 68)
                    .background(.white.opacity(0.9), in: Circle())
                    .accessibilityHidden(true)
                Text("live.home.showAllContinueWatching")
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, IoDesign.Space.large)
            }
            .frame(width: IoDesign.landscapeCardWidth)
            .frame(maxHeight: .infinity, alignment: .center)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: IoDesign.cardCornerRadius))
        }
        .buttonStyle(.card)
        .accessibilityIdentifier("live-continue-watching-show-all")
    }

    private func wrappedRows(reservesProgressSpace: Bool) -> some View {
        let cardWidth = usesPortraitCards ? IoDesign.portraitCardWidth : IoDesign.landscapeCardWidth
        let rowCount = (items.count + columnCount - 1) / columnCount

        return LazyVStack(alignment: .leading, spacing: IoDesign.cardGap) {
            ForEach(0..<rowCount, id: \.self) { row in
                let start = row * columnCount
                let end = min(start + columnCount, items.count)
                HStack(alignment: .top, spacing: IoDesign.cardGap) {
                    cards(items[start..<end], reservesProgressSpace: reservesProgressSpace)
                }
                .padding(.horizontal, IoDesign.contentInset)
                .ioFullWidthFocusSection()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, IoDesign.focusRoom)
        .onGeometryChange(for: Int.self) { geometry in
            let availableWidth = geometry.size.width - 2 * IoDesign.contentInset
            return max(1, Int((availableWidth + IoDesign.cardGap) / (cardWidth + IoDesign.cardGap)))
        } action: { count in
            columnCount = count
        }
    }

    private func cards(_ programmes: ArraySlice<Programme>, reservesProgressSpace: Bool) -> some View {
        ForEach(programmes.lazy.map(ProgrammeRowKey.init)) { key in
            let programme = key.programme
            Group {
                if let playEpisode, !programme.isReplayExpired, programme.source != .lasteekraan || programme.hasVideo {
                    Button { playEpisode(programme) } label: {
                        ProgrammeCard(programme: programme, usesPortraitImage: usesPortraitCards, showsSeriesTitle: showsSeriesTitle, reservesProgressSpace: reservesProgressSpace, playsDirectly: true, seriesTitle: seriesTitle)
                    }
                    .accessibilityIdentifier("detail-episode-\(programme.id)")
                } else if let openProgramme {
                    Button { openProgramme(programme) } label: {
                        ProgrammeCard(programme: programme, usesPortraitImage: usesPortraitCards, showsSeriesTitle: showsSeriesTitle, reservesProgressSpace: reservesProgressSpace, seriesTitle: seriesTitle)
                    }
                } else {
                    NavigationLink { ProgrammeDetailView(programme: programme) } label: {
                        ProgrammeCard(programme: programme, usesPortraitImage: usesPortraitCards, showsSeriesTitle: showsSeriesTitle, reservesProgressSpace: reservesProgressSpace, seriesTitle: seriesTitle)
                    }
                }
            }
            .buttonStyle(.card)
            .focused($focusedProgramme, equals: key)
            .contextMenu {
                if let removeFavorite {
                    Button(String(localized: "detail.removeFavorite"), systemImage: "star.slash", role: .destructive) {
                        guard let index = items.firstIndex(where: { ProgrammeRowKey($0) == key }) else { return }
                        let next = items.dropFirst(index + 1).first ?? items.prefix(index).last
                        removeFavorite(programme)
                        focusedProgramme = next.map(ProgrammeRowKey.init)
                    }
                }
                if allowsRemovingProgress {
                    Button(String(localized: "action.removeProgress"), systemImage: "trash", role: .destructive) {
                        removeProgress(for: programme.id)
                    }
                }
            }
        }
    }
}
