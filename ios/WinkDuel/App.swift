import SwiftUI

@main
struct WinkDuelApp: App {
    @StateObject private var game = Game()
    @Environment(\.scenePhase) private var phase
    var body: some SwiftUI.Scene {
        WindowGroup {
            Root(game: game)
                .preferredColorScheme(.dark).statusBarHidden().persistentSystemOverlays(.hidden).defersSystemGestures(on: .all)
                .onChange(of: phase) { _, p in if p == .active { game.awake(true) } else if p == .background { game.awake(false) } }
        }
    }
}
