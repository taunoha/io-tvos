import SwiftUI
import UIKit

private struct OpenProgrammeDetailKey: EnvironmentKey {
    static let defaultValue: @MainActor (Programme) -> Void = { _ in }
}

extension EnvironmentValues {
    var openProgrammeDetail: @MainActor (Programme) -> Void {
        get { self[OpenProgrammeDetailKey.self] }
        set { self[OpenProgrammeDetailKey.self] = newValue }
    }
}

struct IoRootView: View {
    let history: WatchHistory
    let favorites: ProgrammeFavorites
    var body: some View {
        IoTabController(history: history, favorites: favorites)
            .ignoresSafeArea()
    }
}

/// UIKit's tvOS tab transition inserts snapshots into its tab content views.
/// Give every tab a UIKit-owned root rather than a UIHostingController root.
private struct IoTabController: UIViewControllerRepresentable {
    let history: WatchHistory
    let favorites: ProgrammeFavorites

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator: NSObject, UITabBarControllerDelegate {
        weak var selectedTab: UIViewController?

        func open(_ programme: Programme, in controller: UITabBarController) {
            guard let tab = controller.viewControllers?.compactMap({ $0 as? IoTabContentController })
                .first(where: { $0.catalogueSource == programme.source }) else { return }
            tab.openProgramme?(programme)
            selectedTab = tab
            controller.selectedViewController = tab
        }

        func selectTab(_ viewController: UIViewController) {
            guard selectedTab !== viewController else { return }
            selectedTab = viewController
            (viewController as? IoTabContentController)?.resetNavigation?()
        }

        func tabBarController(_ tabBarController: UITabBarController, didSelect viewController: UIViewController) {
            selectTab(viewController)
        }
    }

    func makeUIViewController(context: Context) -> UITabBarController {
        let controller = UITabBarController()
        controller.view.tintColor = .white
        let coordinator = context.coordinator
        let openDetail: @MainActor (Programme) -> Void = { [weak controller, weak coordinator] programme in
            guard let controller else { return }
            coordinator?.open(programme, in: controller)
        }

        func styled<Content: View>(_ content: Content) -> some View {
            content
                .font(IoDesign.body)
                .environment(history)
                .environment(favorites)
                .environment(\.openProgrammeDetail, openDetail)
                .tint(.white)
                .preferredColorScheme(.dark)
        }

        func tab<Content: View>(_ title: String, id: String, content: Content,
                                catalogueSource: CatalogueSource? = nil) -> UIViewController {
            func rootView(programme: Programme? = nil) -> some View {
                styled(IoTabNavigation(content: content, programme: programme).id(UUID()))
            }

            let host = UIHostingController(rootView: rootView())
            let item = UITabBarItem(title: title, image: nil, selectedImage: nil)
            item.accessibilityLabel = title
            item.accessibilityIdentifier = id
            let tab = IoTabContentController(host: host, item: item, catalogueSource: catalogueSource)
            tab.resetNavigation = { [weak host] in host?.rootView = rootView() }
            tab.openProgramme = { [weak host] programme in host?.rootView = rootView(programme: programme) }
            return tab
        }

        let searchIcon = UIImage(
            systemName: "magnifyingglass",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: IoDesign.tabIconSize, weight: .semibold)
        )
        let searchItem = UITabBarItem(title: nil, image: searchIcon, selectedImage: nil)
        searchItem.accessibilityLabel = String(localized: "tab.search")
        searchItem.accessibilityIdentifier = "tab-search"
        let searchNavigation = UINavigationController()
        searchNavigation.setNavigationBarHidden(true, animated: false)
        let search = ProgrammeSearch(history: history) { [weak searchNavigation] programme in
            let detail = styled(ProgrammeDetailView(programme: programme))
            searchNavigation?.pushViewController(UIHostingController(rootView: detail), animated: true)
        }
        searchNavigation.viewControllers = [search.makeController()]
        let searchTab = IoTabContentController(host: searchNavigation, item: searchItem, catalogueSource: nil)
        searchTab.resetNavigation = { [weak searchNavigation] in
            searchNavigation?.popToRootViewController(animated: false)
        }

        let continueTab = tab(
            String(localized: "tab.continueWatching"), id: "tab-continueWatching", content: ContinueWatchingView()
        )
        let liveHome = LiveHomeView { [weak controller, weak coordinator, weak continueTab] in
            guard let controller, let coordinator, let continueTab else { return }
            coordinator.selectTab(continueTab)
            controller.selectedViewController = continueTab
        }
        controller.viewControllers = [
            tab(String(localized: "tab.live"), id: "tab-live", content: liveHome),
            tab(String(localized: "tab.guide"), id: "tab-guide", content: TelekavaView()),
            tab(String(localized: "tab.catalogue"), id: "tab-catalogue", content: CatalogueView(), catalogueSource: .jupiter),
            tab(String(localized: "tab.kids"), id: "tab-kids", content: CatalogueView(source: .lasteekraan), catalogueSource: .lasteekraan),
            continueTab,
            searchTab
        ]
        context.coordinator.selectedTab = controller.selectedViewController
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: UITabBarController, context: Context) {}
}

private struct IoTabNavigation<Content: View>: View {
    let content: Content
    let programme: Programme?
    @State private var showsProgramme: Bool

    init(content: Content, programme: Programme?) {
        self.content = content
        self.programme = programme
        _showsProgramme = State(initialValue: programme != nil)
    }

    var body: some View {
        NavigationStack {
            content.navigationDestination(isPresented: $showsProgramme) {
                if let programme {
                    ProgrammeDetailView(programme: programme)
                }
            }
        }
    }
}

private final class IoTabContentController: UIViewController {
    private let host: UIViewController
    let catalogueSource: CatalogueSource?
    var resetNavigation: (() -> Void)?
    var openProgramme: ((Programme) -> Void)?

    init(host: UIViewController, item: UITabBarItem, catalogueSource: CatalogueSource?) {
        self.host = host
        self.catalogueSource = catalogueSource
        super.init(nibName: nil, bundle: nil)
        tabBarItem = item
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var preferredFocusEnvironments: [UIFocusEnvironment] { [host] }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        addChild(host)
        host.view.backgroundColor = .clear
        host.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(host.view)
        NSLayoutConstraint.activate([
            host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            host.view.topAnchor.constraint(equalTo: view.topAnchor),
            host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        host.didMove(toParent: self)
    }
}
