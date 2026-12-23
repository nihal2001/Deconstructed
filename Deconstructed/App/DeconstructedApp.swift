import SwiftUI

@main
struct DeconstructedApp: App {
    @State private var model = AppModel(environment: .make())

    init() {
        // Navigation titles in Bricolage Grotesque, ink on the paper ground. Bars stay clear so
        // each screen's ground runs under them.
        let ink = UIColor(hex: Theme.inkHex)
        let large = Bricolage.uiFont(size: 34, weight: 800, relativeTo: .largeTitle)
        let inline = Bricolage.uiFont(size: 17, weight: 700, relativeTo: .headline)
        UINavigationBar.appearance().largeTitleTextAttributes = [.font: large, .foregroundColor: ink]
        UINavigationBar.appearance().titleTextAttributes = [.font: inline, .foregroundColor: ink]
        if #unavailable(iOS 26) {
            let nav = UINavigationBarAppearance()
            nav.configureWithTransparentBackground()
            nav.largeTitleTextAttributes = [.font: large, .foregroundColor: ink]
            nav.titleTextAttributes = [.font: inline, .foregroundColor: ink]
            UINavigationBar.appearance().standardAppearance = nav
            UINavigationBar.appearance().compactAppearance = nav
            UINavigationBar.appearance().scrollEdgeAppearance = nav
        }

        // Search fields are strips of pale paper laid on the ground, so they stand out from it.
        UISearchTextField.appearance().backgroundColor = UIColor(hex: Theme.paleHex)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .tint(Theme.tint)
                // One look everywhere: cut paper, sheets included.
                .preferredColorScheme(.light)
                .task { await model.bootstrap() }
        }
    }
}
