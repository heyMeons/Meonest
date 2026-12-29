import AppKit
import Foundation

enum MeonSuiteProduct: String, CaseIterable, Identifiable {
    case meonest
    case meonow
    case meonum

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .meonest: return "Meonest"
        case .meonow: return "Meonow"
        case .meonum: return "Meonum"
        }
    }

    var iconResourceBaseName: String {
        switch self {
        case .meonest: return "Meonest-1024"
        case .meonow: return "Meonow-1024"
        case .meonum: return "Meonum-1024"
        }
    }
}

@MainActor
enum MeonBrandAssets {
    /// Canonical desktop app icon (`Meonest`, Apple HIG squircle `.icns`) loaded directly from bundle resources
    /// so neither macOS LaunchServices icon caching nor bare debug binaries can ever show a stale icon.
    static let desktopAppIcon: NSImage = {
        if let icnsURL = Bundle.main.url(forResource: "AppIcon", withExtension: "icns"),
           let img = NSImage(contentsOf: icnsURL), img.isValid {
            return img
        }
        for candidate in devResourcesRoots() {
            let icnsURL = candidate.appendingPathComponent("AppIcon.icns")
            if let img = NSImage(contentsOf: icnsURL), img.isValid {
                return img
            }
        }
        return NSApp?.applicationIconImage ?? NSImage(size: NSSize(width: 128, height: 128))
    }()

    private static var suiteCache: [MeonSuiteProduct: NSImage] = [:]

    /// Loads the crisp 1024×1024 1:1 full-bleed artwork for `Meonest`, `Meonow`, or `Meonum`.
    static func suiteSquareIcon(for product: MeonSuiteProduct) -> NSImage {
        if let cached = suiteCache[product] {
            return cached
        }
        let baseName = product.iconResourceBaseName
        if let url = Bundle.main.url(forResource: baseName, withExtension: "png", subdirectory: "SuiteIcons"),
           let img = NSImage(contentsOf: url), img.isValid {
            suiteCache[product] = img
            return img
        }
        for root in devResourcesRoots() {
            let url = root
                .appendingPathComponent("SuiteIcons", isDirectory: true)
                .appendingPathComponent("\(baseName).png")
            if let img = NSImage(contentsOf: url), img.isValid {
                suiteCache[product] = img
                return img
            }
        }
        if product == .meonest {
            return desktopAppIcon
        }
        return desktopAppIcon
    }

    private static func devResourcesRoots() -> [URL] {
        var roots: [URL] = []
        let cwdRes = URL(fileURLWithPath: FileManager.default.currentDirectoryPath, isDirectory: true)
            .appendingPathComponent("Resources", isDirectory: true)
        roots.append(cwdRes)

        if let exeURL = Bundle.main.executableURL {
            var cursor = exeURL.deletingLastPathComponent()
            for _ in 0..<6 {
                let candidate = cursor.appendingPathComponent("Resources", isDirectory: true)
                if FileManager.default.fileExists(atPath: candidate.path) {
                    roots.append(candidate)
                    break
                }
                let parent = cursor.deletingLastPathComponent()
                if parent.path == cursor.path { break }
                cursor = parent
            }
        }
        return roots
    }
}
