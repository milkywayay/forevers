import UIKit

/// Push 进次级页面时自动隐藏 TabBar（适用于 Tab 内所有 NavigationStack）
enum NavigationControllerTabBarHider {
    private static var installed = false

    static func installIfNeeded() {
        guard !installed else { return }
        installed = true

        guard
            let original = class_getInstanceMethod(
                UINavigationController.self,
                #selector(UINavigationController.pushViewController(_:animated:))
            ),
            let swizzled = class_getInstanceMethod(
                UINavigationController.self,
                #selector(UINavigationController.ail_pushViewController(_:animated:))
            )
        else { return }

        method_exchangeImplementations(original, swizzled)
    }
}

private extension UINavigationController {
    @objc func ail_pushViewController(_ viewController: UIViewController, animated: Bool) {
        if viewControllers.count >= 1 {
            viewController.hidesBottomBarWhenPushed = true
        }
        ail_pushViewController(viewController, animated: animated)
    }
}
