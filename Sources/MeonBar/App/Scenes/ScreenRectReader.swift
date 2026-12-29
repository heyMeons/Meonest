import AppKit
import SwiftUI

protocol ScreenRectDeliveryTask: AnyObject {
    func cancel()
}

protocol ScreenRectDeliveryScheduling: AnyObject {
    @discardableResult
    func schedule(after delay: TimeInterval, _ action: @escaping () -> Void) -> ScreenRectDeliveryTask
}

private final class MainQueueScreenRectDeliveryScheduler: ScreenRectDeliveryScheduling {
    static let shared = MainQueueScreenRectDeliveryScheduler()

    @discardableResult
    func schedule(after delay: TimeInterval, _ action: @escaping () -> Void) -> ScreenRectDeliveryTask {
        let work = DispatchWorkItem(block: action)
        if delay > 0 {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
        } else {
            DispatchQueue.main.async(execute: work)
        }
        return work
    }
}

extension DispatchWorkItem: ScreenRectDeliveryTask {}

/// Reads a SwiftUI host's frame in AppKit screen coordinates. Delivery is asynchronous because
/// writing SwiftUI state synchronously from `layout()` is undefined.
///
/// **只有一种投递方式：每个不同的矩形都按顺序送达，重复的丢掉。** 曾经还有一档 50ms 尾去抖，
/// 专给悬停气泡用——那时每张卡各自量自己的锚点，悬停时卡片矩形逐帧变，不去抖会把 chip
/// 反复重算。2026-08-18 悬停改成整条一块跟踪区之后，锚点由条上的命中帧直接算出来，
/// 卡片不再自己量，那一档就没有任何调用点了，连同它的 `pendingRect` / 去抖分支一起删掉。
struct ScreenRectReader: NSViewRepresentable {
    var scheduler: ScreenRectDeliveryScheduling = MainQueueScreenRectDeliveryScheduler.shared
    let onChange: (CGRect) -> Void

    func makeNSView(context: Context) -> NSView {
        TrackingView(scheduler: scheduler, onChange: onChange)
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        guard let view = nsView as? TrackingView else { return }
        view.update(onChange: onChange)
        view.report()
    }

    static func dismantleNSView(_ nsView: NSView, coordinator: ()) {
        (nsView as? TrackingView)?.tearDown()
    }

    final class TrackingView: NSView {
        private let scheduler: ScreenRectDeliveryScheduling
        private var onChange: (CGRect) -> Void
        private var lastQueuedImmediateRect: CGRect?
        private var lastReported: CGRect?
        private var pendingTasks: [UUID: ScreenRectDeliveryTask] = [:]
        private var deliveryGeneration: UInt64 = 0
        /// 宿主窗口移动 / 换屏 / 父级滚动裁剪区变化的观察者，见 `observeWindowAndClipMovement`。
        private var windowObservers: [NSObjectProtocol] = []

        init(
            scheduler: ScreenRectDeliveryScheduling = MainQueueScreenRectDeliveryScheduler.shared,
            onChange: @escaping (CGRect) -> Void
        ) {
            self.scheduler = scheduler
            self.onChange = onChange
            super.init(frame: .zero)
        }

        required init?(coder: NSCoder) { fatalError() }

        deinit {
            pendingTasks.values.forEach { $0.cancel() }
            windowObservers.forEach(NotificationCenter.default.removeObserver)
        }

        func tearDown() {
            removeWindowObservers()
            cancelPendingDelivery()
        }

        private func removeWindowObservers() {
            windowObservers.forEach(NotificationCenter.default.removeObserver)
            windowObservers.removeAll()
        }

        func update(onChange: @escaping (CGRect) -> Void) {
            self.onChange = onChange
        }

        override func viewDidMoveToSuperview() {
            super.viewDidMoveToSuperview()
            observeWindowAndClipMovement()
            if window != nil {
                report()
            }
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            observeWindowAndClipMovement()
            guard window != nil else {
                cancelPendingDelivery()
                return
            }
            report()
        }

        /// **窗口移动与水平滚动都要重新上报。**
        ///
        /// `layout()` 只在本视图自身需要布局时触发；整个面板换屏 / 上下移动、或者父级 `ScrollView`
        /// 横向滚动（改变 `NSClipView.bounds`）、同尺寸位移都不触发自身 `layout()`。
        private func observeWindowAndClipMovement() {
            removeWindowObservers()
            guard let window else { return }
            let center = NotificationCenter.default
            for name in [NSWindow.didMoveNotification, NSWindow.didResizeNotification, NSWindow.didChangeScreenNotification] {
                windowObservers.append(
                    center.addObserver(forName: name, object: window, queue: .main) { [weak self] _ in
                        self?.report()
                    }
                )
            }
            var ancestor = superview
            while let current = ancestor {
                if let clipView = current as? NSClipView {
                    clipView.postsBoundsChangedNotifications = true
                    windowObservers.append(
                        center.addObserver(forName: NSView.boundsDidChangeNotification, object: clipView, queue: .main) { [weak self] _ in
                            self?.report()
                        }
                    )
                }
                ancestor = current.superview
            }
        }

        override func setFrameOrigin(_ newOrigin: NSPoint) {
            super.setFrameOrigin(newOrigin)
            report()
        }

        override func setFrameSize(_ newSize: NSSize) {
            super.setFrameSize(newSize)
            report()
        }

        override func layout() {
            super.layout()
            report()
        }

        func report() {
            guard let window else { return }
            enqueue(window.convertToScreen(convert(bounds, to: nil)))
        }

        func enqueue(_ rect: CGRect) {
            guard rect != lastQueuedImmediateRect else { return }
            lastQueuedImmediateRect = rect
            schedule(after: 0) { [weak self] in self?.deliverIfChanged(rect) }
        }

        func cancelPendingDelivery() {
            cancelScheduledTasks(incrementGeneration: true)
            lastQueuedImmediateRect = nil
        }

        private func schedule(after delay: TimeInterval, action: @escaping () -> Void) {
            let id = UUID()
            let generation = deliveryGeneration
            let task = scheduler.schedule(after: delay) { [weak self] in
                guard let self else { return }
                self.pendingTasks.removeValue(forKey: id)
                guard self.deliveryGeneration == generation else { return }
                action()
            }
            pendingTasks[id] = task
        }

        private func cancelScheduledTasks(incrementGeneration: Bool) {
            pendingTasks.values.forEach { $0.cancel() }
            pendingTasks.removeAll()
            if incrementGeneration { deliveryGeneration &+= 1 }
        }

        private func deliverIfChanged(_ rect: CGRect) {
            guard rect != lastReported else { return }
            lastReported = rect
            onChange(rect)
        }
    }
}
