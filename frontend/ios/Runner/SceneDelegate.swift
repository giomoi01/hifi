import Flutter
import UIKit

class SceneDelegate: FlutterSceneDelegate {
  private var privacyBlurView: UIVisualEffectView?

  override func sceneWillResignActive(_ scene: UIScene) {
    super.sceneWillResignActive(scene)
    guard privacyBlurView == nil, let window = self.window else { return }
    let blurView = UIVisualEffectView(effect: UIBlurEffect(style: .regular))
    blurView.frame = window.bounds
    blurView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    window.addSubview(blurView)
    privacyBlurView = blurView
  }

  override func sceneDidBecomeActive(_ scene: UIScene) {
    super.sceneDidBecomeActive(scene)
    privacyBlurView?.removeFromSuperview()
    privacyBlurView = nil
  }
}
