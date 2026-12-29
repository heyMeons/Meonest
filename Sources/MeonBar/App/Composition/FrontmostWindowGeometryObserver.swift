import AppKit
@preconcurrency import ApplicationServices
import Foundation

/// Observes geometry changes for only the active app's focused window.
/// `AXObserver` is never mutated while its `CFRunLoopSource` is attached to `CFRunLoopGetMain()`,
/// and callback refcons use a retained weak-owner box released on the main thread after source removal.
@MainActor
final class FrontmostWindowGeometryObserver {
    enum Event {
        case focusedWindowChanged
        case windowCreated
        case geometryChanged
        case windowDestroyed
    }

    nonisolated private final class ObserverCallbackBox: @unchecked Sendable {
        nonisolated(unsafe) weak var owner: FrontmostWindowGeometryObserver?

        init(owner: FrontmostWindowGeometryObserver) {
            self.owner = owner
        }
    }

    nonisolated private final class ObservationSession: @unchecked Sendable {
        let pid: pid_t
        let generation: UInt64
        let observer: AXObserver
        let appElement: AXUIElement
        let box: ObserverCallbackBox
        let retainedBox: Unmanaged<ObserverCallbackBox>
        nonisolated(unsafe) var focusedElement: AXUIElement?
        nonisolated(unsafe) var isSourceInstalled = false
        nonisolated(unsafe) var isStopped = false
        nonisolated(unsafe) var pendingMutations = 0

        init(
            pid: pid_t,
            generation: UInt64,
            observer: AXObserver,
            appElement: AXUIElement,
            box: ObserverCallbackBox,
            retainedBox: Unmanaged<ObserverCallbackBox>
        ) {
            self.pid = pid
            self.generation = generation
            self.observer = observer
            self.appElement = appElement
            self.box = box
            self.retainedBox = retainedBox
        }
    }

    nonisolated private static let messagingTimeout: Float = 0.25

    var onEvent: ((Event) -> Void)?

    nonisolated(unsafe) private var activeSession: ObservationSession?
    private var activePID: pid_t?
    private var isActivating = false
    private var observationGeneration: UInt64 = 0
    nonisolated(unsafe) private var refreshTask: Task<Void, Never>?
    private var needsTrailingRefresh = false

    /// Serial queue for cross-process `AXObserver` add/remove Mach round-trips.
    /// Invariant: an `AXObserver` is touched on `registrationQueue` ONLY while its run-loop source
    /// is NOT installed in `CFRunLoopGetMain()`.
    nonisolated private static let registrationQueue = DispatchQueue(
        label: "local.meon.meonbar.frontmost-ax-registration"
    )

    deinit {
        refreshTask?.cancel()
        guard let session = activeSession else { return }
        activeSession = nil
        if Thread.isMainThread {
            Self.teardownSessionOnMain(session)
        } else {
            DispatchQueue.main.async {
                Self.teardownSessionOnMain(session)
            }
        }
    }

    func start(pid: pid_t?) {
        activate(pid: pid)
    }

    func activate(pid: pid_t?) {
        if activePID == pid, activeSession != nil || isActivating {
            if activeSession != nil {
                requestFocusedRefresh()
            }
            return
        }

        stopObservation()
        activePID = pid
        observationGeneration &+= 1
        guard let pid else { return }

        let generation = observationGeneration
        isActivating = true
        let box = ObserverCallbackBox(owner: self)
        nonisolated(unsafe) let retainedBox = Unmanaged.passRetained(box)

        Self.registrationQueue.async { [weak self] in
            let refcon = retainedBox.toOpaque()
            var createdObserver: AXObserver?
            guard AXObserverCreate(pid, Self.callback, &createdObserver) == .success,
                  let newObserver = createdObserver else {
                DispatchQueue.main.async { [weak self] in
                    box.owner = nil
                    retainedBox.release()
                    MainActor.assumeIsolated {
                        guard let self, self.observationGeneration == generation else { return }
                        self.isActivating = false
                    }
                }
                return
            }

            let app = AXUIElementCreateApplication(pid)
            _ = AXUIElementSetMessagingTimeout(app, Self.messagingTimeout)
            AXObserverAddNotification(
                newObserver,
                app,
                kAXFocusedWindowChangedNotification as CFString,
                refcon
            )
            AXObserverAddNotification(
                newObserver,
                app,
                kAXWindowCreatedNotification as CFString,
                refcon
            )

            let session = ObservationSession(
                pid: pid,
                generation: generation,
                observer: newObserver,
                appElement: app,
                box: box,
                retainedBox: retainedBox
            )

            DispatchQueue.main.async { [weak self] in
                guard let self else {
                    Self.teardownSessionOnMain(session)
                    return
                }
                MainActor.assumeIsolated {
                    guard self.activePID == pid, self.observationGeneration == generation else {
                        Self.teardownSessionOnMain(session)
                        return
                    }
                    self.isActivating = false
                    CFRunLoopAddSource(
                        CFRunLoopGetMain(),
                        AXObserverGetRunLoopSource(newObserver),
                        .commonModes
                    )
                    session.isSourceInstalled = true
                    self.activeSession = session
                    self.requestFocusedRefresh()
                }
            }
        }
    }

    func stop() {
        activePID = nil
        isActivating = false
        observationGeneration &+= 1
        refreshTask?.cancel()
        refreshTask = nil
        needsTrailingRefresh = false
        stopObservation()
        onEvent = nil
    }

    private func stopObservation() {
        isActivating = false
        guard let session = activeSession else { return }
        activeSession = nil
        Self.teardownSessionOnMain(session)
    }

    nonisolated private static func teardownSessionOnMain(_ session: ObservationSession) {
        guard !session.isStopped else { return }
        session.isStopped = true
        session.box.owner = nil
        if session.isSourceInstalled {
            CFRunLoopRemoveSource(
                CFRunLoopGetMain(),
                AXObserverGetRunLoopSource(session.observer),
                .commonModes
            )
            session.isSourceInstalled = false
        }
        nonisolated(unsafe) let observer = session.observer
        nonisolated(unsafe) let appElement = session.appElement
        nonisolated(unsafe) let focusedElement = session.focusedElement
        session.focusedElement = nil
        nonisolated(unsafe) let retainedBox = session.retainedBox
        registrationQueue.async {
            if let focusedElement {
                AXObserverRemoveNotification(
                    observer,
                    focusedElement,
                    kAXWindowMovedNotification as CFString
                )
                AXObserverRemoveNotification(
                    observer,
                    focusedElement,
                    kAXWindowResizedNotification as CFString
                )
                AXObserverRemoveNotification(
                    observer,
                    focusedElement,
                    kAXUIElementDestroyedNotification as CFString
                )
            }
            AXObserverRemoveNotification(
                observer,
                appElement,
                kAXFocusedWindowChangedNotification as CFString
            )
            AXObserverRemoveNotification(
                observer,
                appElement,
                kAXWindowCreatedNotification as CFString
            )
            DispatchQueue.main.async {
                _ = observer
                retainedBox.release()
            }
        }
    }

    private func requestFocusedRefresh() {
        guard let pid = activePID, activeSession != nil else { return }
        guard refreshTask == nil else {
            needsTrailingRefresh = true
            return
        }

        let generation = observationGeneration
        refreshTask = Task.detached { [weak self] in
            let element = Self.readFocusedWindow(pid: pid)
            guard !Task.isCancelled else { return }
            await MainActor.run { [weak self] in
                self?.finishFocusedRefresh(
                    element,
                    pid: pid,
                    generation: generation
                )
            }
        }
    }

    private func finishFocusedRefresh(
        _ element: AXUIElement?,
        pid: pid_t,
        generation: UInt64
    ) {
        refreshTask = nil
        guard activePID == pid,
              observationGeneration == generation,
              let session = activeSession,
              !session.isStopped else {
            if needsTrailingRefresh {
                needsTrailingRefresh = false
                requestFocusedRefresh()
            }
            return
        }

        if let element {
            retargetFocusedElement(element, in: session)
            onEvent?(.focusedWindowChanged)
        } else {
            retargetFocusedElement(nil, in: session)
        }

        if needsTrailingRefresh {
            needsTrailingRefresh = false
            requestFocusedRefresh()
        }
    }

    private func retargetFocusedElement(_ nextElement: AXUIElement?, in session: ObservationSession) {
        guard !session.isStopped else { return }
        if session.focusedElement == nil && nextElement == nil { return }
        if let current = session.focusedElement, let next = nextElement, CFEqual(current, next) {
            return
        }

        // Detach the run-loop source on main BEFORE mutating `AXObserver` on `registrationQueue`,
        // and re-attach on main only after all queued mutations finish.
        if session.isSourceInstalled {
            CFRunLoopRemoveSource(
                CFRunLoopGetMain(),
                AXObserverGetRunLoopSource(session.observer),
                .commonModes
            )
            session.isSourceInstalled = false
        }

        nonisolated(unsafe) let previousElement = session.focusedElement
        nonisolated(unsafe) let nextTargetElement = nextElement
        session.focusedElement = nextElement
        session.pendingMutations += 1
        nonisolated(unsafe) let observer = session.observer
        nonisolated(unsafe) let retainedBox = session.retainedBox

        Self.registrationQueue.async { [weak self] in
            let refcon = retainedBox.toOpaque()
            if let previousElement {
                AXObserverRemoveNotification(
                    observer,
                    previousElement,
                    kAXWindowMovedNotification as CFString
                )
                AXObserverRemoveNotification(
                    observer,
                    previousElement,
                    kAXWindowResizedNotification as CFString
                )
                AXObserverRemoveNotification(
                    observer,
                    previousElement,
                    kAXUIElementDestroyedNotification as CFString
                )
            }
            if let nextTargetElement {
                _ = AXUIElementSetMessagingTimeout(nextTargetElement, Self.messagingTimeout)
                AXObserverAddNotification(
                    observer,
                    nextTargetElement,
                    kAXWindowMovedNotification as CFString,
                    refcon
                )
                AXObserverAddNotification(
                    observer,
                    nextTargetElement,
                    kAXWindowResizedNotification as CFString,
                    refcon
                )
                AXObserverAddNotification(
                    observer,
                    nextTargetElement,
                    kAXUIElementDestroyedNotification as CFString,
                    refcon
                )
            }
            DispatchQueue.main.async { [weak self] in
                session.pendingMutations -= 1
                guard !session.isStopped, session.pendingMutations == 0 else { return }
                MainActor.assumeIsolated {
                    guard let self, self.activeSession === session else { return }
                    CFRunLoopAddSource(
                        CFRunLoopGetMain(),
                        AXObserverGetRunLoopSource(session.observer),
                        .commonModes
                    )
                    session.isSourceInstalled = true
                }
            }
        }
    }

    private func handleNotification(_ notification: CFString) {
        let name = notification as String
        if name == (kAXFocusedWindowChangedNotification as String) {
            onEvent?(.focusedWindowChanged)
            requestFocusedRefresh()
        } else if name == (kAXWindowCreatedNotification as String) {
            onEvent?(.windowCreated)
            requestFocusedRefresh()
        } else if name == (kAXWindowMovedNotification as String)
            || name == (kAXWindowResizedNotification as String) {
            onEvent?(.geometryChanged)
        } else if name == (kAXUIElementDestroyedNotification as String) {
            onEvent?(.windowDestroyed)
            if let session = activeSession {
                retargetFocusedElement(nil, in: session)
            }
            requestFocusedRefresh()
        }
    }

    nonisolated private static func readFocusedWindow(pid: pid_t) -> AXUIElement? {
        let app = AXUIElementCreateApplication(pid)
        _ = AXUIElementSetMessagingTimeout(app, Self.messagingTimeout)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(
            app,
            kAXFocusedWindowAttribute as CFString,
            &value
        ) == .success,
        let value,
        CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }

    private static let callback: AXObserverCallback = { _, _, notification, refcon in
        guard let refcon, Thread.isMainThread else { return }
        let box = Unmanaged<ObserverCallbackBox>
            .fromOpaque(refcon)
            .takeUnretainedValue()
        MainActor.assumeIsolated {
            box.owner?.handleNotification(notification)
        }
    }
}
