import SwiftUI

@main
struct FixateApp: App {
    init() {
        Typography.register()
        Typography.styleNavigationBars()
    }

    var body: some Scene {
        WindowGroup {
            HomeView()
                .interBody()
        }
    }
}
