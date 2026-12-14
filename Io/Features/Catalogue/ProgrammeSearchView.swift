import SwiftUI
import UIKit

final class ProgrammeSearch: UIHostingController<ProgrammeSearchView>, UISearchResultsUpdating {
    init(history: WatchHistory, openProgramme: @escaping (Programme) -> Void) {
        super.init(rootView: ProgrammeSearchView(history: history, openProgramme: openProgramme))
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func makeController() -> UISearchContainerViewController {
        let controller = UISearchController(searchResultsController: self)
        controller.searchResultsUpdater = self
        controller.searchBar.placeholder = String(localized: "search.placeholder")
        return UISearchContainerViewController(searchController: controller)
    }

    func updateSearchResults(for searchController: UISearchController) {
        let phrase = (searchController.searchBar.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if phrase != rootView.query { rootView.query = phrase }
    }
}

struct ProgrammeSearchView: View {
    let history: WatchHistory
    let openProgramme: (Programme) -> Void
    var query = ""

    var body: some View {
        SearchResults(query: query, history: history, openProgramme: openProgramme)
            .id(query)
            .environment(history)
            .font(IoDesign.body)
            .ignoresSafeArea(.container, edges: [.horizontal, .bottom])
    }
}

private struct SearchResults: View {
    let query: String
    let history: WatchHistory
    let openProgramme: (Programme) -> Void
    @State private var programmes: [Programme] = []
    @State private var seenIDs: Set<Int> = []
    @FocusState private var focusedID: Int?
    @State private var returnID: Int?
    @State private var columns = 1
    @State private var page = 1
    @State private var hasMore = true
    @State private var failed = false
    @State private var requestedPage: Int? = 1

    private var firstRowFocused: Bool {
        guard let focusedID else { return false }
        return programmes.prefix(columns).contains { $0.id == focusedID }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: IoDesign.sectionHeadingGap) {
                if !programmes.isEmpty {
                    Text(String(localized: "search.results")).font(IoDesign.sectionTitle)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: IoDesign.landscapeCardWidth, maximum: IoDesign.landscapeCardWidth),
                                                 spacing: IoDesign.cardGap, alignment: .topLeading)],
                              alignment: .leading, spacing: IoDesign.cardGap) {
                        ForEach(programmes) { programme in
                            Button {
                                returnID = programme.id
                                openProgramme(programme)
                            } label: {
                                SearchProgrammeCard(programme: programme, history: history)
                            }
                            .buttonStyle(.card)
                            .focused($focusedID, equals: programme.id)
                            .accessibilityIdentifier("search-result-\(programme.id)")
                        }
                    }
                    .padding(.vertical, IoDesign.focusRoom)
                    .overlay(alignment: .bottom) {
                        if hasMore && !failed && requestedPage == nil {
                            Color.clear
                                .frame(height: IoDesign.landscapeCardWidth)
                                .allowsHitTesting(false)
                                .accessibilityHidden(true)
                                .onScrollVisibilityChange(threshold: 0.1) { visible in
                                    if visible { requestedPage = page }
                                }
                        }
                    }
                }
                if query.isEmpty {
                    Text(String(localized: "search.prompt")).foregroundStyle(.secondary)
                } else if failed {
                    Button(String(localized: "search.failed")) {
                        failed = false
                        requestedPage = page
                    }
                } else if hasMore {
                    ProgressView(programmes.isEmpty ? String(localized: "search.searching") : String(localized: "search.loadingMore"))
                } else if programmes.isEmpty {
                    Text(String(localized: "search.empty"))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, IoDesign.contentInset)
            .padding(.vertical, IoDesign.focusRoom)
        }
        .ioScrollToTopOnFocus(firstRowFocused)
        .onGeometryChange(for: Int.self) { geometry in
            let width = geometry.size.width - 2 * IoDesign.contentInset
            return max(1, Int((width + IoDesign.cardGap) / (IoDesign.landscapeCardWidth + IoDesign.cardGap)))
        } action: { columns = $0 }
        .defaultFocus($focusedID, returnID)
        .onAppear {
            if let returnID {
                focusedID = returnID
                self.returnID = nil
            }
        }
        .task(id: requestedPage) {
            guard !query.isEmpty, requestedPage != nil else { return }
            await loadNextPage()
        }
    }

    private func loadNextPage() async {
        do {
            if page == 1 { try await Task.sleep(for: .milliseconds(450)) }
            while hasMore {
                let batch = try await OnDemandAPI.search(query, page: page)
                try Task.checkCancellation()
                let additions = batch.programmes.filter { seenIDs.insert($0.id).inserted }
                programmes.append(contentsOf: additions)
                hasMore = batch.hasMore
                page += 1
                if !additions.isEmpty { break }
            }
        } catch {
            guard !Task.isCancelled else { return }
            failed = true
        }
        requestedPage = nil
    }
}
