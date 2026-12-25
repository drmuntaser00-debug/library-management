import Flutter
import UIKit

/// مسؤول عن نافذة التطبيق مع دورة حياة UIScene (المطلوبة مع iOS 26 SDK / Xcode 27).
/// FlutterSceneDelegate بتجهّز الـ FlutterViewController اللي في Main.storyboard.
@available(iOS 13.0, *)
class SceneDelegate: FlutterSceneDelegate {
  override func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    if let url = connectionOptions.urlContexts.first?.url {
      DeepLinkBridge.shared.handle(url: url)
    }
    super.scene(scene, willConnectTo: session, options: connectionOptions)
  }

  override func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
    if let url = URLContexts.first?.url {
      DeepLinkBridge.shared.handle(url: url)
    }
    super.scene(scene, openURLContexts: URLContexts)
  }
}
