import Darwin
import Foundation

enum MeonHelperLocator {
    static func binaryURL(named name: String) -> URL? {
        let fm = FileManager.default
        if let execURL = Bundle.main.executableURL {
            let execDir = execURL.deletingLastPathComponent()
            // Inside dist/MeonBar.app/Contents/MacOS -> ../Helpers/<name>
            let appHelpers = execDir.deletingLastPathComponent()
                .appendingPathComponent("Helpers")
                .appendingPathComponent(name)
            if fm.isExecutableFile(atPath: appHelpers.path) {
                return appHelpers
            }
            // Ancestor lookup when running bare binary via `swift run` (.build/<triple>/debug/MeonBar)
            var ancestor = execDir
            for _ in 0..<6 {
                let next = ancestor.deletingLastPathComponent()
                if next.path == ancestor.path { break }
                ancestor = next
                let devCandidate = ancestor.appendingPathComponent(".build/helpers").appendingPathComponent(name)
                if fm.isExecutableFile(atPath: devCandidate.path) {
                    return devCandidate
                }
                let distCandidate = ancestor
                    .appendingPathComponent("dist/MeonBar.app/Contents/Helpers")
                    .appendingPathComponent(name)
                if fm.isExecutableFile(atPath: distCandidate.path) {
                    return distCandidate
                }
            }
        }
        // Working-directory fallbacks: .build/helpers/<name> & dist/MeonBar.app/Contents/Helpers/<name>
        let cwd = URL(fileURLWithPath: fm.currentDirectoryPath)
        let devHelper = cwd.appendingPathComponent(".build/helpers").appendingPathComponent(name)
        if fm.isExecutableFile(atPath: devHelper.path) {
            return devHelper
        }
        let distHelper = cwd
            .appendingPathComponent("dist/MeonBar.app/Contents/Helpers")
            .appendingPathComponent(name)
        if fm.isExecutableFile(atPath: distHelper.path) {
            return distHelper
        }
        return nil
    }
}

enum MeonHelperProcess {
    static func runBoundedProbe(
        url: URL,
        arguments: [String],
        timeout: TimeInterval = 4.0
    ) -> Data? {
        let proc = Process()
        proc.executableURL = url
        proc.arguments = arguments

        let outPipe = Pipe()
        let errPipe = Pipe()
        proc.standardInput = FileHandle.nullDevice
        proc.standardOutput = outPipe
        proc.standardError = errPipe

        do {
            try proc.run()
        } catch {
            return nil
        }

        final class TimeoutState: @unchecked Sendable {
            let lock = NSLock()
            var timedOut = false
        }
        let state = TimeoutState()
        let watchdog = DispatchWorkItem {
            state.lock.lock()
            state.timedOut = true
            state.lock.unlock()
            if proc.isRunning {
                proc.terminate()
                let pid = proc.processIdentifier
                if pid > 0 {
                    DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 0.4) {
                        if proc.isRunning {
                            _ = Darwin.kill(pid, SIGKILL)
                        }
                    }
                }
            }
        }
        DispatchQueue.global(qos: .utility).asyncAfter(
            deadline: .now() + max(0.2, timeout),
            execute: watchdog
        )

        // Drain stderr concurrently so full stderr buffers never deadlock the child
        let errGroup = DispatchGroup()
        errGroup.enter()
        DispatchQueue.global(qos: .utility).async {
            _ = try? errPipe.fileHandleForReading.readToEnd()
            errGroup.leave()
        }

        let outData = try? outPipe.fileHandleForReading.readToEnd()
        errGroup.wait()
        proc.waitUntilExit()
        watchdog.cancel()

        state.lock.lock()
        let didTimeout = state.timedOut
        state.lock.unlock()
        if didTimeout {
            return nil
        }
        return outData
    }
}

final class MeonJSONLHelperProcess {
    private let binaryURL: URL
    private let arguments: [String]
    private var process: Process?
    private var stdinPipe: Pipe?
    private var stdoutPipe: Pipe?
    private var readBuffer = Data()
    private let readLock = NSLock()
    private let writeLock = NSLock()

    var onMessage: (@Sendable ([String: Any]) -> Void)?
    var onTermination: (@Sendable (Int32) -> Void)?

    init(binaryURL: URL, arguments: [String]) {
        self.binaryURL = binaryURL
        self.arguments = arguments
    }

    var isRunning: Bool {
        process?.isRunning ?? false
    }

    func start() -> Bool {
        guard process == nil else { return true }
        let proc = Process()
        proc.executableURL = binaryURL
        proc.arguments = arguments

        let inPipe = Pipe()
        let outPipe = Pipe()
        _ = Darwin.fcntl(inPipe.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
        proc.standardInput = inPipe
        proc.standardOutput = outPipe
        proc.standardError = FileHandle.nullDevice

        outPipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty else {
                handle.readabilityHandler = nil
                return
            }
            self?.consumeStdout(data)
        }

        proc.terminationHandler = { [weak self] finished in
            outPipe.fileHandleForReading.readabilityHandler = nil
            self?.clearPipesOnExit(matchingOutPipe: outPipe)
            self?.onTermination?(finished.terminationStatus)
        }

        do {
            try proc.run()
            self.process = proc
            self.stdinPipe = inPipe
            self.stdoutPipe = outPipe
            return true
        } catch {
            outPipe.fileHandleForReading.readabilityHandler = nil
            return false
        }
    }

    func send(_ payload: [String: Any]) {
        guard let proc = process, proc.isRunning,
              var data = try? JSONSerialization.data(withJSONObject: payload) else {
            return
        }
        data.append(0x0A)
        writeLock.lock()
        let inPipe = stdinPipe
        defer { writeLock.unlock() }
        guard let inPipe else { return }
        do {
            try inPipe.fileHandleForWriting.write(contentsOf: data)
        } catch {
            // Child closed stdin during exit; ignore broken pipe safely
        }
    }

    func stop() {
        send(["cmd": "quit"])
        let proc = process
        process = nil

        writeLock.lock()
        let inPipe = stdinPipe
        stdinPipe = nil
        let retainedOutPipe = stdoutPipe
        writeLock.unlock()

        if let inPipe {
            do {
                try inPipe.fileHandleForWriting.close()
            } catch {}
        }

        // Do NOT close/release stdoutPipe until the child exits so teardown JSON writes never hit SIGPIPE.
        if let proc, proc.isRunning {
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 0.6) { [weak self] in
                if proc.isRunning {
                    proc.terminate()
                }
                DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 0.4) { [weak self] in
                    retainedOutPipe?.fileHandleForReading.readabilityHandler = nil
                    if let retainedOutPipe {
                        self?.clearPipesOnExit(matchingOutPipe: retainedOutPipe)
                    }
                }
            }
        } else {
            retainedOutPipe?.fileHandleForReading.readabilityHandler = nil
            if let retainedOutPipe {
                clearPipesOnExit(matchingOutPipe: retainedOutPipe)
            }
        }
    }

    private func clearPipesOnExit(matchingOutPipe: Pipe) {
        writeLock.lock()
        if stdoutPipe === matchingOutPipe {
            stdoutPipe = nil
        }
        writeLock.unlock()
    }

    private func consumeStdout(_ data: Data) {
        var messages: [[String: Any]] = []
        readLock.lock()
        readBuffer.append(data)
        while let newlineIdx = readBuffer.firstIndex(of: 0x0A) {
            let lineData = readBuffer.subdata(in: readBuffer.startIndex..<newlineIdx)
            readBuffer.removeSubrange(readBuffer.startIndex...newlineIdx)
            if !lineData.isEmpty,
               let obj = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any] {
                messages.append(obj)
            }
        }
        readLock.unlock()
        for obj in messages {
            onMessage?(obj)
        }
    }
}
