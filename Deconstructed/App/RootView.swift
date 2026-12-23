import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Group {
            switch model.phase {
            case .launching:
                ZStack {
                    AmbientBackground()
                    ProgressView().controlSize(.large)
                }
            case .signedOut:
                SignInView()
            case .unavailable:
                ReconnectView()
            case .signedIn:
                if model.hasAcceptedTerms {
                    MainTabs()
                } else {
                    TermsGateView()
                }
            }
        }
        .animation(.easeInOut(duration: 0.25), value: model.phase)
        .toast($model.toast)
    }
}

/// Shown at launch when a signed-in person's session or data can't be reached.
struct ReconnectView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ZStack {
            AmbientBackground()
            VStack(alignment: .leading, spacing: Theme.spacing) {
                Text("Can't connect")
                    .font(.display(.largeTitle, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Text("You're still signed in. Deconstructed needs a connection to load your restaurants, and it will carry on when one is back.")
                    .font(.body)
                    .foregroundStyle(Theme.inkSoft)
                AsyncButton("Try again") { await model.bootstrap() }
                    .buttonStyle(.primary)
                Button("Sign out") { Task { await model.signOut() } }
                    .buttonStyle(.secondary)
            }
            .padding(Theme.spacing)
        }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(15))
                if !Task.isCancelled { await model.bootstrap() }
            }
        }
    }
}

struct MainTabs: View {
    @Environment(AppModel.self) private var model
    /// How much of the bottom the floating bar (and the demo tag) covers, above the home indicator.
    @State private var barHeight: CGFloat = 84
    /// The bar steps aside while typing, the way the system tab bar sat under the keyboard.
    @State private var keyboardUp = false

    var body: some View {
        @Bindable var model = model
        // The system tab view keeps each tab's lifecycle (appearing, refreshing, keyboard focus),
        // with its own bar hidden in favour of the floating one.
        TabView(selection: $model.selectedTab) {
            ForEach(AppTab.allCases, id: \.self) { tab in
                screen(for: tab)
                    .environment(\.ground, tab.ground)
                    .environment(\.floatingBarInset, keyboardUp ? 0 : barHeight)
                    .toolbar(.hidden, for: .tabBar)
                    .tag(tab)
            }
        }
        .overlay(alignment: .bottom) {
            if !keyboardUp {
                VStack(spacing: 8) {
                    if model.isDemo { DemoRibbon() }
                    FloatingTabBar(selection: $model.selectedTab) { tab in
                        // Tapping the tab you're on goes back to its first screen.
                        model.openRoot(of: tab)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 6)
                .onGeometryChange(for: CGFloat.self) { $0.size.height + 6 } action: { barHeight = $0 }
                .transition(.opacity)
            }
        }
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            withAnimation(.easeOut(duration: 0.2)) { keyboardUp = true }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            withAnimation(.easeOut(duration: 0.2)) { keyboardUp = false }
        }
    }

    @ViewBuilder
    private func screen(for tab: AppTab) -> some View {
        switch tab {
        case .discover: DiscoverView()
        case .map: MapScreen()
        case .rankings: RankingsView()
        case .friends: FriendsView()
        case .profile: ProfileView()
        }
    }
}

extension AppTab {
    var title: String {
        switch self {
        case .discover: "Discover"
        case .map: "Map"
        case .rankings: "Rankings"
        case .friends: "Friends"
        case .profile: "Profile"
        }
    }

    var symbol: String {
        switch self {
        case .discover: "magnifyingglass"
        case .map: "map"
        case .rankings: "list.number"
        case .friends: "person.2"
        case .profile: "person.crop.circle"
        }
    }

    /// The paper each tab sits on.
    var ground: Ground {
        switch self {
        case .discover: .find
        case .map: .map
        case .rankings: .rank
        case .friends: .friends
        case .profile: .profile
        }
    }
}

/// The tabs, as a dark pill floating over the screen, like the app's main buttons. The tab
/// you're on is circled by the pen ring, washed faintly in that tab's own paper colour.
struct FloatingTabBar: View {
    @Binding var selection: AppTab
    /// Called when the tab already showing is tapped again.
    var reselect: (AppTab) -> Void = { _ in }
    @ScaledMetric(relativeTo: .caption2) private var labelSize: CGFloat = 10.5
    @ScaledMetric(relativeTo: .body) private var glyphSize: CGFloat = 18

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(AppTab.allCases.enumerated()), id: \.element) { index, tab in
                let on = tab == selection
                Button {
                    if on { reselect(tab) } else { selection = tab }
                } label: {
                    VStack(spacing: 2) {
                        Image(systemName: tab.symbol)
                            .font(.system(size: glyphSize, weight: .medium))
                            .frame(width: 34, height: 30)
                            .penRing(on, stain: tab.ground.color.opacity(0.3), ink: Theme.pale,
                                     inset: EdgeInsets(top: 6, leading: 4, bottom: 4, trailing: 4))
                        Text(tab.title)
                            .font(.system(size: labelSize, weight: .semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .foregroundStyle(on ? Theme.pale : Theme.pale.opacity(0.7))
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.squish)
                .accessibilityLabel(tab.title)
                .accessibilityValue("Tab \(index + 1) of \(AppTab.allCases.count)")
                .accessibilityAddTraits(on ? [.isSelected, .isButton] : .isButton)
                .accessibilityShowsLargeContentViewer { Label(tab.title, systemImage: tab.symbol) }
            }
        }
        .padding(.horizontal, 6)
        .frame(minHeight: 66)
        .background(Theme.night, in: Capsule())
        .shadow(color: Theme.night.opacity(0.16), radius: 0, x: 0, y: 6)
        // The bar keeps its size at the largest text sizes; long-press shows each tab large.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .environment(\.colorScheme, .light)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isTabBar)
        .accessibilityLabel("Tabs")
    }
}

/// Always visible in the demo, on every tab: a small paper tag above the tab bar.
struct DemoRibbon: View {
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "theatermasks.fill").imageScale(.small).foregroundStyle(Theme.warning)
            ViewThatFits(in: .horizontal) {
                Text("Demo mode · fictional restaurants and people")
                Text("Demo mode")
            }
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(Theme.night)
        .lineLimit(1)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Theme.pale, in: Capsule())
        // An ink edge, so it stands clear of pale paper scrolling under it.
        .overlay { Capsule().strokeBorder(Theme.night, lineWidth: 1.5) }
        .environment(\.colorScheme, .light)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Demo mode. Restaurants and people shown are fictional.")
    }
}

/// Destinations shared by every tab's navigation stack.
enum Route: Hashable {
    case restaurant(placeID: String)
    case visit(Visit, author: UserProfile?)
    case user(UserProfile)
    case rankingSystems
    case system(UUID)
    /// The full Want to try and Visited lists.
    case saved, visited
}

private struct FloatingBarInsetKey: EnvironmentKey {
    static let defaultValue: CGFloat = 0
}

extension EnvironmentValues {
    /// How much of the bottom the floating tab bar covers. Zero outside the tabs (sheets, sign in).
    var floatingBarInset: CGFloat {
        get { self[FloatingBarInsetKey.self] }
        set { self[FloatingBarInsetKey.self] = newValue }
    }
}

private struct ClearsFloatingBar: ViewModifier {
    @Environment(\.floatingBarInset) private var inset

    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .bottom, spacing: 0) {
            if inset > 0 { Color.clear.frame(height: inset).allowsHitTesting(false) }
        }
    }
}

extension View {
    /// Keeps this screen's content clear of the floating tab bar; scrolling content still runs
    /// under it.
    func clearsFloatingBar() -> some View {
        modifier(ClearsFloatingBar())
    }

    /// Every tab's root calls this inside its navigation stack: it adds the shared destinations
    /// and keeps the root and every pushed screen clear of the floating tab bar.
    func appRoutes() -> some View {
        clearsFloatingBar()
            .navigationDestination(for: Route.self) { route in
                Group {
                    switch route {
                    case .restaurant(let placeID): RestaurantProfileView(placeID: placeID)
                    case .visit(let visit, let author): VisitDetailView(visitID: visit.id, snapshot: visit, author: author)
                    case .user(let profile): UserProfileView(user: profile)
                    case .rankingSystems: RankingSystemsView()
                    case .system(let id): SystemDetailView(systemID: id)
                    case .saved: SavedListView()
                    case .visited: VisitedListView()
                    }
                }
                .clearsFloatingBar()
            }
    }
}
