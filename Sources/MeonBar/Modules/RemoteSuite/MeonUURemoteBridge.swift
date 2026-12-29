import CoreGraphics
import Darwin
import Foundation
import IOKit
import IOKit.pwr_mgt

@_silgen_name("proc_name")
private func meonProcName(_ pid: Int32, _ buffer: UnsafeMutableRawPointer?, _ buffersize: UInt32) -> Int32

// MARK: - Lightweight In-Process UU Remote Session Probe

enum MeonUURemoteSessionProbe {
    /// Detects whether an incoming UU Remote session is currently active in-process (< 0.5 ms, zero subprocesses).
    static func isSessionActive() -> Bool {
        if hasUURemoteServerDisplaySleepAssertion() {
            return true
        }
        return hasUURemoteServerOverlayWindow()
    }

    private static func hasUURemoteServerDisplaySleepAssertion() -> Bool {
        var assertionsRef: Unmanaged<CFDictionary>?
        guard IOPMCopyAssertionsByProcess(&assertionsRef) == kIOReturnSuccess,
              let byPid = assertionsRef?.takeRetainedValue() as? [AnyHashable: Any] else {
            return false
        }

        let targetAssertionType = kIOPMAssertionTypePreventUserIdleDisplaySleep as String
        var commBuf = [CChar](repeating: 0, count: 256)

        for (pidKey, rawList) in byPid {
            guard let list = rawList as? [[String: Any]], !list.isEmpty else { continue }
            var pidIsUUServer = false
            if let pidNum = pidKey as? NSNumber {
                let pid = pidNum.int32Value
                if pid > 1 {
                    commBuf.withUnsafeMutableBytes { raw in
                        _ = meonProcName(pid, raw.baseAddress, UInt32(raw.count))
                    }
                    if String(cString: commBuf) == "UURemoteServer" {
                        pidIsUUServer = true
                    }
                }
            }

            for item in list {
                var itemIsUUServer = pidIsUUServer
                if !itemIsUUServer, let pname = item["Process Name"] as? String, pname == "UURemoteServer" {
                    itemIsUUServer = true
                }
                guard itemIsUUServer else { continue }

                let assertionType = (item[kIOPMAssertionTypeKey as String] as? String)
                    ?? (item["AssertType"] as? String)
                    ?? (item["AssertionTrueType"] as? String)
                if assertionType == targetAssertionType {
                    return true
                }
            }
        }
        return false
    }

    private static func hasUURemoteServerOverlayWindow() -> Bool {
        guard let winList = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]] else {
            return false
        }
        for win in winList {
            if let owner = win[kCGWindowOwnerName as String] as? String, owner == "UURemoteServer" {
                return true
            }
        }
        return false
    }
}
