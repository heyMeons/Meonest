import AppKit
import MeonBarModulesCore
import SwiftUI

extension AIProviderKind {
    var iconResourceName: String {
        MeonAgentID.from(provider: self).iconResourceName
    }

    var fallbackAppBundleIDs: [String] {
        MeonAgentID.from(provider: self).detectAppBundleIDs
    }
}

@MainActor
private enum MeonProviderIconCache {
    private static var cache: [String: NSImage] = [:]
    private static var negativeCache: Set<String> = []

    static func image(named resourceName: String, fallbackBundleIDs: [String] = []) -> NSImage? {
        let cacheKey = fallbackBundleIDs.isEmpty
            ? resourceName
            : "\(resourceName)|\(fallbackBundleIDs.joined(separator: ","))"
        if let hit = cache[cacheKey] {
            return hit
        }
        if negativeCache.contains(cacheKey) {
            return nil
        }
        if let url = Bundle.main.url(
            forResource: resourceName,
            withExtension: "png",
            subdirectory: "ProviderIcons"
        ),
           let bundled = NSImage(contentsOf: url) {
            cache[cacheKey] = bundled
            return bundled
        }
        for bid in fallbackBundleIDs {
            if let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bid) {
                let icon = NSWorkspace.shared.icon(forFile: appURL.path)
                cache[cacheKey] = icon
                return icon
            }
        }
        negativeCache.insert(cacheKey)
        return nil
    }
}

struct MeonProviderBrandIcon: View {
    let provider: AIProviderKind
    var size: CGFloat = 26
    var muted: Bool = false

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let agent = MeonAgentID.from(provider: provider)
        if !agent.usesApplicationArtwork {
            MeonAgentBrandIcon(agent: agent, size: size, muted: muted)
        } else if let image = MeonProviderIconCache.image(
            named: provider.iconResourceName,
            fallbackBundleIDs: provider.fallbackAppBundleIDs
        ) {
            Image(nsImage: image)
                .renderingMode(.original)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .frame(width: size, height: size)
                .opacity(muted ? 0.55 : 1.0)
                .accessibilityHidden(true)
        } else {
            Image(systemName: provider.symbolName)
                .font(.system(size: max(10, size * 0.48), weight: .semibold))
                .foregroundStyle(muted ? Color.secondary : MeonAccent.adaptiveBlue(colorScheme))
                .frame(width: size, height: size)
                .background(
                    RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                        .fill(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.06))
                )
                .accessibilityHidden(true)
        }
    }
}

/// Full 18-agent brand tile matching QuotaView's `AgentSettingsIcon` contrast rule:
/// full macOS application icons render directly; monochrome vector marks get a crisp white tile.
struct MeonAgentBrandIcon: View {
    let agent: MeonAgentID
    var size: CGFloat = 26
    var muted: Bool = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        let isAppArtwork = agent.usesApplicationArtwork
        let markSize = isAppArtwork ? size * 1.16 : size * 0.78

        ZStack {
            if !isAppArtwork {
                Color.white
            }
            if let image = MeonProviderIconCache.image(
                named: agent.iconResourceName,
                fallbackBundleIDs: agent.detectAppBundleIDs
            ) {
                Image(nsImage: image)
                    .renderingMode(.original)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .frame(width: markSize, height: markSize)
            } else {
                Image(systemName: "cpu")
                    .font(.system(size: size * 0.46, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
        .clipShape(shape)
        .opacity(muted ? 0.55 : 1.0)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}
