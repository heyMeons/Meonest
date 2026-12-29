import Foundation

/// 目录变更监视：`open(path, O_EVTONLY)` + `DispatchSourceFileSystemObject`，
/// ~0.3s 防抖后回主线程回调。封面刷新、废纸篓空/满、弹窗实时刷新共用。
///
/// fd 生命周期：fd 只在 source 的 cancel handler 里 close（绝不先 close 再 cancel，
/// 否则 fd 可能被复用后误关别人的）；`stop()` 幂等，deinit 兜底。
final class DirectoryWatcher {
    private static let maxReopenAttempts = 5
    private static let reopenRetryBaseDelay: TimeInterval = 0.2

    private let path: String
    private var source: DispatchSourceFileSystemObject?
    private var debounceWorkItem: DispatchWorkItem?
    private var reopenWorkItem: DispatchWorkItem?
    private var isStopped = false
    private let debounceInterval: TimeInterval
    private let onChange: () -> Void

    /// 路径打不开（不存在/无权限）返回 nil，调用方自行降级。回调保证在主线程。
    init?(path: String, debounce: TimeInterval = 0.3, onChange: @escaping () -> Void) {
        self.path = path
        self.debounceInterval = debounce
        self.onChange = onChange

        let fd = open(path, O_EVTONLY)
        guard fd >= 0 else { return nil }
        installSource(fd: fd)
    }

    private func installSource(fd: Int32) {
        let newSource = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .rename, .delete, .revoke],
            queue: .main
        )
        newSource.setCancelHandler { close(fd) }
        newSource.setEventHandler { [weak self, weak newSource] in
            guard let self, !self.isStopped, let activeSource = newSource else { return }
            let flags = activeSource.data
            self.scheduleChange()
            if !flags.intersection([.delete, .rename, .revoke]).isEmpty {
                if self.source === activeSource {
                    self.source = nil
                }
                activeSource.cancel()
                self.reopenWatchedPath(attempt: 0)
            }
        }
        newSource.resume()
        self.source = newSource
    }

    private func reopenWatchedPath(attempt: Int) {
        reopenWorkItem?.cancel()
        reopenWorkItem = nil
        guard !isStopped else { return }

        let fd = open(path, O_EVTONLY)
        if fd >= 0 {
            source?.cancel()
            source = nil
            installSource(fd: fd)
            scheduleChange()
            return
        }

        guard attempt < Self.maxReopenAttempts else { return }
        let delay = Self.reopenRetryBaseDelay * Double(attempt + 1)
        let work = DispatchWorkItem { [weak self] in
            guard let self, !self.isStopped else { return }
            self.reopenWatchedPath(attempt: attempt + 1)
        }
        reopenWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    /// 主队列上防抖：事件风暴（批量拷贝）只触发一次回调。
    private func scheduleChange() {
        debounceWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            guard let self, !self.isStopped else { return }
            self.onChange()
        }
        debounceWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + debounceInterval, execute: item)
    }

    func stop() {
        isStopped = true
        reopenWorkItem?.cancel()
        reopenWorkItem = nil
        debounceWorkItem?.cancel()
        debounceWorkItem = nil
        source?.cancel()
        source = nil
    }

    deinit {
        isStopped = true
        reopenWorkItem?.cancel()
        debounceWorkItem?.cancel()
        source?.cancel()
    }
}
