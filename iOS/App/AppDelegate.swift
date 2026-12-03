import UIKit

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {}

/// Named in Info.plist.
final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    private let controller = GameViewController()

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: scene)
        window.rootViewController = controller
        window.makeKeyAndVisible()
        self.window = window
    }

    func sceneDidBecomeActive(_ scene: UIScene) { controller.resume() }
    func sceneWillResignActive(_ scene: UIScene) { controller.suspend() }
    func sceneDidEnterBackground(_ scene: UIScene) { controller.openPauseMenu() }
}
