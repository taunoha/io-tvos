import SwiftUI
import UIKit

final class ProgrammeSearch: UIViewController, UISearchResultsUpdating, UICollectionViewDelegate {
    private enum Section: Int { case heading, results, status }
    private enum Item: Hashable {
        case heading, programme(Int), prompt, loading, empty, retry
    }

    private let collectionView = UICollectionView(frame: .zero, collectionViewLayout: ProgrammeSearch.layout())
    private let history: WatchHistory
    private let openProgramme: (Programme) -> Void
    private var dataSource: UICollectionViewDiffableDataSource<Section, Item>!
    private var programmes: [Int: Programme] = [:]
    private var query = ""
    private var nextPage: Int?
    private var request: Task<Void, Never>?

    init(history: WatchHistory, openProgramme: @escaping (Programme) -> Void) {
        self.history = history
        self.openProgramme = openProgramme
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func makeController() -> UISearchContainerViewController {
        let controller = UISearchController(searchResultsController: self)
        controller.searchResultsUpdater = self
        controller.searchBar.placeholder = String(localized: "search.placeholder")
        return UISearchContainerViewController(searchController: controller)
    }

    deinit { request?.cancel() }

    private static func layout() -> UICollectionViewLayout {
        UICollectionViewCompositionalLayout { index, environment in
            let grid = index == Section.results.rawValue
            let inset = max(0, IoDesign.contentInset - environment.container.effectiveContentInsets.leading)
            let height = NSCollectionLayoutDimension.estimated(grid ? 360 : IoDesign.sectionTitleLineHeight)
            let width = grid ? NSCollectionLayoutDimension.absolute(IoDesign.landscapeCardWidth) : .fractionalWidth(1)
            let item = NSCollectionLayoutItem(layoutSize: .init(widthDimension: width, heightDimension: height))
            let group = NSCollectionLayoutGroup.horizontal(
                layoutSize: .init(widthDimension: .fractionalWidth(1), heightDimension: height), subitems: [item]
            )
            group.interItemSpacing = .fixed(IoDesign.cardGap)
            let section = NSCollectionLayoutSection(group: group)
            section.interGroupSpacing = IoDesign.cardGap
            section.contentInsets = .init(top: IoDesign.focusRoom, leading: inset,
                                          bottom: 0, trailing: inset)
            return section
        }
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        // Keep the grid below the keyboard so Up can reach the tab bar.
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(collectionView)
        NSLayoutConstraint.activate([
            collectionView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            collectionView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            collectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        ])
        collectionView.delegate = self
        collectionView.backgroundColor = .clear
        collectionView.remembersLastFocusedIndexPath = true
        let registration = UICollectionView.CellRegistration<UICollectionViewCell, Item> { [weak self] cell, _, item in
            guard let self else { return }
            if case .programme(let id) = item {
                cell.accessibilityIdentifier = "search-result-\(id)"
            } else {
                cell.accessibilityIdentifier = nil
            }
            cell.configurationUpdateHandler = { cell, state in
                cell.layer.cornerRadius = IoDesign.cardCornerRadius
                cell.layer.borderColor = UIColor.label.cgColor
                cell.layer.borderWidth = state.isFocused ? 4 : 0
                cell.transform = state.isFocused && !UIAccessibility.isReduceMotionEnabled ? CGAffineTransform(scaleX: 1.07, y: 1.07) : .identity
            }
            cell.contentConfiguration = UIHostingConfiguration {
                self.content(for: item)
                    .font(IoDesign.body)
                    .environment(self.history)
            }.margins(.all, 0)
        }
        dataSource = UICollectionViewDiffableDataSource(collectionView: collectionView) { collection, path, item in
            collection.dequeueConfiguredReusableCell(using: registration, for: path, item: item)
        }
        showStatus(.prompt)
    }

    @ViewBuilder
    private func content(for item: Item) -> some View {
        switch item {
        case .heading:
            Text(String(localized: "search.results")).font(IoDesign.sectionTitle).frame(maxWidth: .infinity, alignment: .leading)
        case .programme(let id):
            if let programme = programmes[id] {
                ProgrammeCard(programme: programme, reservesProgressSpace: history.entry(for: id) != nil)
            }
        case .prompt:
            Text(String(localized: "search.prompt")).foregroundStyle(.secondary)
        case .loading:
            ProgressView(programmes.isEmpty ? String(localized: "search.searching") : String(localized: "search.loadingMore"))
        case .empty:
            Text(String(localized: "search.empty"))
        case .retry:
            Text(String(localized: "search.failed"))
                .accessibilityAddTraits(.isButton)
                .padding().background(.regularMaterial, in: Capsule())
        }
    }

    func updateSearchResults(for searchController: UISearchController) {
        let phrase = (searchController.searchBar.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard phrase != query else { return }
        loadViewIfNeeded()
        request?.cancel()
        request = nil
        query = phrase
        programmes.removeAll()
        nextPage = phrase.isEmpty ? nil : 1
        if phrase.isEmpty {
            showStatus(.prompt)
        } else {
            loadNextPage()
        }
    }

    private func showStatus(_ status: Item?, additions: [Item] = []) {
        var snapshot = NSDiffableDataSourceSnapshot<Section, Item>()
        snapshot.appendSections([.heading, .results, .status])
        if !programmes.isEmpty {
            snapshot.appendItems([.heading], toSection: .heading)
            let previous = dataSource.snapshot().itemIdentifiers(inSection: .results)
            snapshot.appendItems(previous + additions, toSection: .results)
        }
        if let status { snapshot.appendItems([status], toSection: .status) }
        // An empty collection would otherwise take focus from the keyboard.
        collectionView.isUserInteractionEnabled = !programmes.isEmpty || status == .retry
        dataSource.apply(snapshot, animatingDifferences: false)
    }

    private func loadNextPage() {
        guard let page = nextPage, request == nil else { return }
        request = Task { [weak self, query] in
            guard !Task.isCancelled else { return }
            self?.showStatus(.loading)
            do {
                if page == 1 { try await Task.sleep(for: .milliseconds(450)) }
                let batch = try await OnDemandAPI.search(query, page: page)
                guard let self, !Task.isCancelled else { return }
                request = nil
                var additions: [Item] = []
                for programme in batch.programmes where programmes[programme.id] == nil {
                    programmes[programme.id] = programme
                    additions.append(.programme(programme.id))
                }
                nextPage = batch.hasMore ? page + 1 : nil
                if additions.isEmpty, batch.hasMore {
                    loadNextPage()
                } else {
                    showStatus(programmes.isEmpty ? .empty : nil, additions: additions)
                }
            } catch {
                guard let self, !Task.isCancelled else { return }
                request = nil
                showStatus(.retry)
            }
        }
    }

    func collectionView(_ collectionView: UICollectionView, willDisplay cell: UICollectionViewCell, forItemAt indexPath: IndexPath) {
        // Start fetching before focus reaches the last row.
        let columns = max(1, Int((collectionView.bounds.width - 2 * IoDesign.contentInset + IoDesign.cardGap)
                                  / (IoDesign.landscapeCardWidth + IoDesign.cardGap)))
        guard nextPage != nil, request == nil, indexPath.section == Section.results.rawValue,
              indexPath.item >= programmes.count - 2 * columns,
              dataSource.snapshot().itemIdentifiers(inSection: .status).isEmpty else { return }
        loadNextPage()
    }

    func collectionView(_ collectionView: UICollectionView, canFocusItemAt indexPath: IndexPath) -> Bool {
        switch dataSource.itemIdentifier(for: indexPath) {
        case .programme, .retry: true
        default: false
        }
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        collectionView.deselectItem(at: indexPath, animated: false)
        switch dataSource.itemIdentifier(for: indexPath) {
        case .programme(let id):
            if let programme = programmes[id] { openProgramme(programme) }
        case .retry: loadNextPage()
        default: break
        }
    }
}
