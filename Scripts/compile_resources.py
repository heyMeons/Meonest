#!/usr/bin/env python3
import json
import pathlib
import shutil
import subprocess
import sys
import tempfile


def escape_strings(s: str) -> str:
    return (
        s.replace("\\", "\\\\")
        .replace('"', '\\"')
        .replace("\n", "\\n")
        .replace("\r", "\\r")
        .replace("\t", "\\t")
    )


def debrand(s: str, brand: str = "Meonest") -> str:
    return (
        s.replace("Tungsten Edge 钨极", brand)
        .replace("Tungsten Edge 鎢極", brand)
        .replace("Tungsten Edge", brand)
        .replace("钨极", brand)
        .replace("鎢極", brand)
        .replace("MeonBar", brand)
        .replace("Meonbar", brand)
    )


def compile_xcstrings(
    xcstrings_path: pathlib.Path,
    out_resources: pathlib.Path,
    table_name: str = "Localizable",
) -> None:
    if not xcstrings_path.exists():
        return
    data = json.loads(xcstrings_path.read_text(encoding="utf-8"))
    strings_map = data.get("strings", {})
    source_lang = data.get("sourceLanguage") or "en"

    langs = {"en", "zh-Hans", source_lang}
    for entry in strings_map.values():
        if isinstance(entry, dict):
            locs = entry.get("localizations", {})
            if isinstance(locs, dict):
                for lang_code in locs.keys():
                    if isinstance(lang_code, str) and lang_code.strip():
                        langs.add(lang_code.strip())

    for lang in sorted(langs):
        lproj = out_resources / f"{lang}.lproj"
        lproj.mkdir(parents=True, exist_ok=True)
        lines = []
        for key in sorted(strings_map.keys()):
            entry = strings_map[key]
            if not isinstance(entry, dict):
                continue
            locs = entry.get("localizations", {})
            val = None
            if isinstance(locs, dict) and lang in locs:
                su = locs[lang].get("stringUnit", {})
                if isinstance(su, dict) and isinstance(su.get("value"), str):
                    val = su["value"]
            if val is None and isinstance(locs, dict) and source_lang in locs:
                su = locs[source_lang].get("stringUnit", {})
                if isinstance(su, dict) and isinstance(su.get("value"), str):
                    val = su["value"]
            if val is None:
                if table_name == "InfoPlist":
                    continue
                val = key
            clean_key = escape_strings(debrand(key, "Meonest"))
            clean_val = escape_strings(debrand(val, "Meonest"))
            lines.append(f'"{clean_key}" = "{clean_val}";')
            legacy_key = escape_strings(debrand(key, "MeonBar"))
            if legacy_key != clean_key:
                lines.append(f'"{legacy_key}" = "{clean_val}";')
        (lproj / f"{table_name}.strings").write_text("\n".join(lines) + "\n", encoding="utf-8")


def package_menu_bar_icons(root: pathlib.Path, out_res: pathlib.Path) -> None:
    icons_dir = root / "Resources" / "MenuBarIcons"
    icon_names = ("MenuBarIcon", "MenuBarIconWordmark", "MenuBarIconClassic")
    for name in icon_names:
        svg_src = icons_dir / f"{name}.imageset" / f"{name}.svg"
        if svg_src.is_file():
            shutil.copy2(svg_src, out_res / f"{name}.svg")

    with tempfile.TemporaryDirectory() as tmp:
        tmp_path = pathlib.Path(tmp)
        swift_src = tmp_path / "render_menubar_icons.swift"
        swift_src.write_text(
            r"""
import AppKit
import Foundation

let outDir = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)

func hasVisibleAlpha(_ rep: NSBitmapImageRep) -> Bool {
    guard let ptr = rep.bitmapData else { return false }
    let total = rep.pixelsWide * rep.pixelsHigh * rep.samplesPerPixel
    var i = 3
    while i < total {
        if ptr[i] > 8 { return true }
        i += 4
    }
    return false
}

func drawFallback(kind: String, cg: CGContext) {
    // Flip to top-left origin in 20x20 coordinate space matching SVG viewBox
    cg.saveGState()
    cg.translateBy(x: 0, y: 20)
    cg.scaleBy(x: 1, y: -1)
    cg.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
    cg.setStrokeColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))

    if kind == "MenuBarIcon" {
        let capsule = CGPath(roundedRect: CGRect(x: 1.25, y: 4.75, width: 17.5, height: 10.5), cornerWidth: 5.25, cornerHeight: 5.25, transform: nil)
        cg.setLineWidth(1.5)
        cg.addPath(capsule)
        cg.strokePath()

        cg.fillEllipse(in: CGRect(x: 5.2 - 1.55, y: 10.0 - 1.55, width: 3.1, height: 3.1))

        let card1 = CGPath(roundedRect: CGRect(x: 7.75, y: 7.75, width: 2.1, height: 4.5), cornerWidth: 0.8, cornerHeight: 0.8, transform: nil)
        cg.addPath(card1)
        cg.fillPath()

        cg.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 0.72))
        let card2 = CGPath(roundedRect: CGRect(x: 10.65, y: 7.75, width: 2.1, height: 4.5), cornerWidth: 0.8, cornerHeight: 0.8, transform: nil)
        cg.addPath(card2)
        cg.fillPath()

        cg.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
        let rightPill = CGPath(roundedRect: CGRect(x: 13.75, y: 8.2, width: 2.6, height: 3.6), cornerWidth: 1.3, cornerHeight: 1.3, transform: nil)
        cg.addPath(rightPill)
        cg.fillPath()
    } else if kind == "MenuBarIconWordmark" {
        let m = CGMutablePath()
        m.move(to: CGPoint(x: 2.0, y: 11.2))
        m.addLine(to: CGPoint(x: 2.0, y: 3.2))
        m.addLine(to: CGPoint(x: 3.8, y: 3.2))
        m.addLine(to: CGPoint(x: 5.8, y: 6.9))
        m.addLine(to: CGPoint(x: 7.8, y: 3.2))
        m.addLine(to: CGPoint(x: 9.6, y: 3.2))
        m.addLine(to: CGPoint(x: 9.6, y: 11.2))
        m.addLine(to: CGPoint(x: 7.9, y: 11.2))
        m.addLine(to: CGPoint(x: 7.9, y: 6.3))
        m.addLine(to: CGPoint(x: 6.35, y: 9.1))
        m.addLine(to: CGPoint(x: 5.25, y: 9.1))
        m.addLine(to: CGPoint(x: 3.7, y: 6.3))
        m.addLine(to: CGPoint(x: 3.7, y: 11.2))
        m.closeSubpath()
        cg.addPath(m)
        cg.fillPath()

        let n = CGMutablePath()
        n.move(to: CGPoint(x: 11.3, y: 11.2))
        n.addLine(to: CGPoint(x: 11.3, y: 3.2))
        n.addLine(to: CGPoint(x: 13.05, y: 3.2))
        n.addLine(to: CGPoint(x: 16.25, y: 8.15))
        n.addLine(to: CGPoint(x: 16.25, y: 3.2))
        n.addLine(to: CGPoint(x: 17.95, y: 3.2))
        n.addLine(to: CGPoint(x: 17.95, y: 11.2))
        n.addLine(to: CGPoint(x: 16.25, y: 11.2))
        n.addLine(to: CGPoint(x: 13.0, y: 6.15))
        n.addLine(to: CGPoint(x: 13.0, y: 11.2))
        n.closeSubpath()
        cg.addPath(n)
        cg.fillPath()

        for r in [
            CGRect(x: 2.0, y: 13.5, width: 3.5, height: 2.6),
            CGRect(x: 6.6, y: 13.5, width: 6.8, height: 2.6),
            CGRect(x: 14.5, y: 13.5, width: 3.5, height: 2.6),
        ] {
            cg.addPath(CGPath(roundedRect: r, cornerWidth: 1.3, cornerHeight: 1.3, transform: nil))
            cg.fillPath()
        }
    } else {
        let badge = CGMutablePath()
        badge.addRoundedRect(in: CGRect(x: 1.75, y: 1.75, width: 16.5, height: 16.5), cornerWidth: 4.0, cornerHeight: 4.0)
        let m = CGMutablePath()
        m.move(to: CGPoint(x: 5.0, y: 14.5))
        m.addLine(to: CGPoint(x: 5.0, y: 5.5))
        m.addLine(to: CGPoint(x: 7.15, y: 5.5))
        m.addLine(to: CGPoint(x: 10.0, y: 10.35))
        m.addLine(to: CGPoint(x: 12.85, y: 5.5))
        m.addLine(to: CGPoint(x: 15.0, y: 5.5))
        m.addLine(to: CGPoint(x: 15.0, y: 14.5))
        m.addLine(to: CGPoint(x: 13.0, y: 14.5))
        m.addLine(to: CGPoint(x: 13.0, y: 8.95))
        m.addLine(to: CGPoint(x: 10.7, y: 12.85))
        m.addLine(to: CGPoint(x: 9.3, y: 12.85))
        m.addLine(to: CGPoint(x: 7.0, y: 8.95))
        m.addLine(to: CGPoint(x: 7.0, y: 14.5))
        m.closeSubpath()
        badge.addPath(m)
        cg.addPath(badge)
        cg.fillPath(using: .evenOdd)
    }
    cg.restoreGState()
}

func renderIcon(kind: String, scale: Int, outURL: URL) throws {
    let px = 20 * scale
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: px,
        pixelsHigh: px,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: px * 4,
        bitsPerPixel: 32
    )!
    rep.size = NSSize(width: 20, height: 20)

    let svgURL = outDir.appendingPathComponent("\(kind).svg")
    var renderedSVG = false
    if let svgImg = NSImage(contentsOf: svgURL), svgImg.isValid {
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSGraphicsContext.current?.imageInterpolation = .high
        svgImg.draw(in: NSRect(x: 0, y: 0, width: 20, height: 20), from: .zero, operation: .copy, fraction: 1.0)
        NSGraphicsContext.restoreGraphicsState()
        renderedSVG = hasVisibleAlpha(rep)
    }

    if !renderedSVG {
        if let ptr = rep.bitmapData {
            memset(ptr, 0, px * px * 4)
        }
        NSGraphicsContext.saveGraphicsState()
        let nsCtx = NSGraphicsContext(bitmapImageRep: rep)!
        NSGraphicsContext.current = nsCtx
        drawFallback(kind: kind, cg: nsCtx.cgContext)
        NSGraphicsContext.restoreGraphicsState()
    }

    // Force monochrome black RGB (#000000) preserving alpha for clean AppKit template rendering
    if let ptr = rep.bitmapData {
        let total = px * px * 4
        var idx = 0
        while idx < total {
            ptr[idx] = 0
            ptr[idx + 1] = 0
            ptr[idx + 2] = 0
            idx += 4
        }
    }

    let png = rep.representation(using: .png, properties: [:])!
    try png.write(to: outURL)
}

for kind in ["MenuBarIcon", "MenuBarIconWordmark", "MenuBarIconClassic"] {
    try renderIcon(kind: kind, scale: 1, outURL: outDir.appendingPathComponent("\(kind).png"))
    try renderIcon(kind: kind, scale: 2, outURL: outDir.appendingPathComponent("\(kind)@2x.png"))
}
""",
            encoding="utf-8",
        )
        subprocess.run(["/usr/bin/swift", str(swift_src), str(out_res)], check=True)


def generate_app_icon(out_icns: pathlib.Path) -> None:
    if out_icns.exists():
        return
    out_icns.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        tmp_path = pathlib.Path(tmp)
        png_1024 = tmp_path / "icon_1024.png"
        swift_src = tmp_path / "render_icon.swift"
        swift_src.write_text(
            r"""
import AppKit
import Foundation

let outPath = CommandLine.arguments[1]
let size = 1024
let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: size,
    pixelsHigh: size,
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

let canvas = CGRect(x: 0, y: 0, width: size, height: size)
let pad: CGFloat = 86
let iconRect = canvas.insetBy(dx: pad, dy: pad)
let bgPath = NSBezierPath(roundedRect: iconRect, xRadius: 196, yRadius: 196)
bgPath.addClip()

let grad = NSGradient(colors: [
    NSColor(calibratedRed: 0.08, green: 0.11, blue: 0.19, alpha: 1.0),
    NSColor(calibratedRed: 0.13, green: 0.21, blue: 0.36, alpha: 1.0),
    NSColor(calibratedRed: 0.09, green: 0.14, blue: 0.24, alpha: 1.0)
])!
grad.draw(in: iconRect, angle: -55)

// Subtle top highlight glow
NSColor(calibratedRed: 0.35, green: 0.72, blue: 1.0, alpha: 0.18).setFill()
NSBezierPath(ovalIn: CGRect(x: 160, y: 620, width: 700, height: 340)).fill()

// Outer glass dock bar capsule
let barRect = CGRect(x: 158, y: 392, width: 708, height: 240)
let barPath = NSBezierPath(roundedRect: barRect, xRadius: 72, yRadius: 72)
NSColor(calibratedWhite: 1.0, alpha: 0.14).setFill()
barPath.fill()
NSColor(calibratedWhite: 1.0, alpha: 0.35).setStroke()
barPath.lineWidth = 8
barPath.stroke()

// Three zones inside the dock: Left (Cyan AI), Center (White Window Cards), Right (Mint Remote/Sys)
let leftPill = NSBezierPath(roundedRect: CGRect(x: 194, y: 446, width: 156, height: 132), xRadius: 40, yRadius: 40)
NSColor(calibratedRed: 0.25, green: 0.80, blue: 1.0, alpha: 0.88).setFill()
leftPill.fill()

let center1 = NSBezierPath(roundedRect: CGRect(x: 382, y: 446, width: 120, height: 132), xRadius: 36, yRadius: 36)
NSColor(calibratedWhite: 1.0, alpha: 0.92).setFill()
center1.fill()

let center2 = NSBezierPath(roundedRect: CGRect(x: 522, y: 446, width: 120, height: 132), xRadius: 36, yRadius: 36)
NSColor(calibratedWhite: 1.0, alpha: 0.65).setFill()
center2.fill()

let rightPill = NSBezierPath(roundedRect: CGRect(x: 674, y: 446, width: 156, height: 132), xRadius: 40, yRadius: 40)
NSColor(calibratedRed: 0.30, green: 0.90, blue: 0.62, alpha: 0.88).setFill()
rightPill.fill()

NSGraphicsContext.restoreGraphicsState()
let png = rep.representation(using: .png, properties: [:])!
try! png.write(to: URL(fileURLWithPath: outPath))
""",
            encoding="utf-8",
        )
        subprocess.run(["/usr/bin/swift", str(swift_src), str(png_1024)], check=True)

        iconset = tmp_path / "AppIcon.iconset"
        iconset.mkdir()
        sizes = [
            ("icon_16x16.png", 16),
            ("icon_16x16@2x.png", 32),
            ("icon_32x32.png", 32),
            ("icon_32x32@2x.png", 64),
            ("icon_128x128.png", 128),
            ("icon_128x128@2x.png", 256),
            ("icon_256x256.png", 256),
            ("icon_256x256@2x.png", 512),
            ("icon_512x512.png", 512),
            ("icon_512x512@2x.png", 1024),
        ]
        for fname, px in sizes:
            subprocess.run(
                ["/usr/bin/sips", "-z", str(px), str(px), str(png_1024), "--out", str(iconset / fname)],
                check=True,
                stdout=subprocess.DEVNULL,
            )
        subprocess.run(["/usr/bin/iconutil", "-c", "icns", str(iconset), "-o", str(out_icns)], check=True)


def main() -> int:
    if len(sys.argv) < 3:
        print("Usage: compile_resources.py <project_root> <app_resources_dir>", file=sys.stderr)
        return 2
    root = pathlib.Path(sys.argv[1])
    out_res = pathlib.Path(sys.argv[2])
    out_res.mkdir(parents=True, exist_ok=True)
    compile_xcstrings(root / "Resources" / "Localizable.xcstrings", out_res, table_name="Localizable")
    compile_xcstrings(root / "Resources" / "InfoPlist.xcstrings", out_res, table_name="InfoPlist")
    package_menu_bar_icons(root, out_res)
    icns = root / "Resources" / "AppIcon.icns"
    generate_app_icon(icns)
    shutil.copy2(icns, out_res / "AppIcon.icns")
    suite_icons_src = root / "Resources" / "SuiteIcons"
    suite_icons_dst = out_res / "SuiteIcons"
    if suite_icons_dst.exists():
        shutil.rmtree(suite_icons_dst)
    if suite_icons_src.is_dir():
        suite_icons_dst.mkdir(parents=True, exist_ok=True)
        for png in sorted(suite_icons_src.glob("*.png")):
            shutil.copy2(png, suite_icons_dst / png.name)
    provider_icons_src = root / "Resources" / "ProviderIcons"
    provider_icons_dst = out_res / "ProviderIcons"
    if provider_icons_dst.exists():
        shutil.rmtree(provider_icons_dst)
    if provider_icons_src.is_dir():
        provider_icons_dst.mkdir(parents=True, exist_ok=True)
        for png in sorted(provider_icons_src.glob("*.png")):
            shutil.copy2(png, provider_icons_dst / png.name)
    shaders_src = root / "Resources" / "Shaders"
    shaders_dst = out_res / "Shaders"
    if shaders_dst.exists():
        shutil.rmtree(shaders_dst)
    if shaders_src.is_dir():
        shaders_dst.mkdir(parents=True, exist_ok=True)
        for item in sorted(shaders_src.iterdir()):
            if item.suffix in (".txt", ".metal"):
                shutil.copy2(item, shaders_dst / item.name)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
