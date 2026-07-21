import SwiftUI
import UIKit

/// 监听 NavigationStack 对应的 UINavigationController 栈深度，驱动主 Tab 底栏显隐
struct TabBarNavigationObserver: UIViewControllerRepresentable {
    @Binding var hideTabBar: Bool
    var isActive: Bool

    func makeCoordinator() -> Coordinator {
        Coordinator(hideTabBar: $hideTabBar, isActive: isActive)
    }

    func makeUIViewController(context: Context) -> ObserverViewController {
        let controller = ObserverViewController()
        controller.coordinator = context.coordinator
        return controller
    }

    func updateUIViewController(_ uiViewController: ObserverViewController, context: Context) {
        context.coordinator.hideTabBar = $hideTabBar
        context.coordinator.isActive = isActive
        uiViewController.coordinator = context.coordinator
        uiViewController.scheduleSync()
    }

    final class Coordinator {
        var hideTabBar: Binding<Bool>
        var isActive: Bool
        private var observation: NSKeyValueObservation?

        init(hideTabBar: Binding<Bool>, isActive: Bool) {
            self.hideTabBar = hideTabBar
            self.isActive = isActive
        }

        func observe(nav: UINavigationController) {
            observation?.invalidate()
            observation = nav.observe(\.viewControllers, options: [.new, .initial]) { [weak self] nav, _ in
                self?.apply(nav: nav)
            }
        }

        func apply(nav: UINavigationController) {
            guard isActive else { return }
            let hide = nav.viewControllers.count > 1
            DispatchQueue.main.async {
                self.hideTabBar.wrappedValue = hide
            }
        }

        deinit {
            observation?.invalidate()
        }
    }

    final class ObserverViewController: UIViewController {
        weak var coordinator: Coordinator?

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            scheduleSync()
        }

        func scheduleSync() {
            DispatchQueue.main.async { [weak self] in
                self?.sync()
            }
        }

        private func sync() {
            guard let coordinator else { return }
            guard let nav = findNavigationController() else {
                if coordinator.isActive {
                    coordinator.hideTabBar.wrappedValue = false
                }
                return
            }
            coordinator.observe(nav: nav)
            coordinator.apply(nav: nav)
        }

        private func findNavigationController() -> UINavigationController? {
            var current: UIViewController? = self
            while let controller = current {
                if let nav = controller.navigationController {
                    return nav
                }
                current = controller.parent
            }
            return nil
        }
    }
}

/// 捕获系统 TabBar 的每一次点击，包括重复点击当前 Tab。
/// 不接管 UITabBarControllerDelegate，避免干扰 SwiftUI 自身的选中逻辑。
struct TabBarTapObserver: UIViewControllerRepresentable {
    var onTap: (Int) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onTap: onTap)
    }

    func makeUIViewController(context: Context) -> ObserverViewController {
        let controller = ObserverViewController()
        controller.coordinator = context.coordinator
        return controller
    }

    func updateUIViewController(_ uiViewController: ObserverViewController, context: Context) {
        context.coordinator.onTap = onTap
        uiViewController.coordinator = context.coordinator
        uiViewController.scheduleAttach()
    }

    static func dismantleUIViewController(
        _ uiViewController: ObserverViewController,
        coordinator: Coordinator
    ) {
        coordinator.detach()
    }

    final class Coordinator: NSObject {
        var onTap: (Int) -> Void
        private weak var tabBar: UITabBar?
        private var tabButtons: [UIControl] = []

        init(onTap: @escaping (Int) -> Void) {
            self.onTap = onTap
        }

        func attach(to tabBar: UITabBar) {
            let buttons = tabBar.subviews
                .compactMap { $0 as? UIControl }
                .sorted { $0.frame.minX < $1.frame.minX }

            guard tabBar !== self.tabBar || !sameButtons(as: buttons) else { return }
            detach()
            self.tabBar = tabBar
            tabButtons = buttons
            tabButtons.forEach {
                $0.addTarget(self, action: #selector(tabButtonTapped(_:)), for: .touchUpInside)
            }
        }

        func detach() {
            tabButtons.forEach {
                $0.removeTarget(self, action: #selector(tabButtonTapped(_:)), for: .touchUpInside)
            }
            tabButtons = []
            tabBar = nil
        }

        private func sameButtons(as buttons: [UIControl]) -> Bool {
            guard tabButtons.count == buttons.count else { return false }
            return zip(tabButtons, buttons).allSatisfy { $0 === $1 }
        }

        @objc private func tabButtonTapped(_ sender: UIControl) {
            guard let index = tabButtons.firstIndex(where: { $0 === sender }) else { return }
            onTap(index)
        }
    }

    final class ObserverViewController: UIViewController {
        weak var coordinator: Coordinator?

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            scheduleAttach()
        }

        override func viewDidLayoutSubviews() {
            super.viewDidLayoutSubviews()
            scheduleAttach()
        }

        func scheduleAttach() {
            DispatchQueue.main.async { [weak self] in
                guard
                    let self,
                    let tabBar = self.tabBarController?.tabBar
                else { return }
                self.coordinator?.attach(to: tabBar)
            }
        }
    }
}

extension View {
    /// 根据导航栈深度同步主 Tab 底栏（用于无 path 的 NavigationStack，如「我的」页）
    func observeTabBarNavigation(hideTabBar: Binding<Bool>, isActive: Bool) -> some View {
        background(TabBarNavigationObserver(hideTabBar: hideTabBar, isActive: isActive))
    }

    /// 根据 path 深度同步主 Tab 底栏（用于带 NavigationPath 的 Tab）
    func syncTabBarVisibility(
        hideTabBar: Binding<Bool>,
        isActive: Bool,
        isPushed: Bool
    ) -> some View {
        onChange(of: isPushed) { pushed in
            guard isActive else { return }
            hideTabBar.wrappedValue = pushed
        }
        .onChange(of: isActive) { active in
            guard active else { return }
            hideTabBar.wrappedValue = isPushed
        }
        .onAppear {
            guard isActive else { return }
            hideTabBar.wrappedValue = isPushed
        }
    }
}
