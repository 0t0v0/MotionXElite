import Foundation
import CoreText
import CoreGraphics
import CoreImage
import UIKit

/// Native CoreText + CoreGraphics typography and Arabic shaping engine.
/// Guarantees connected Arabic letterforms, proper RTL & BiDi mixed Arabic/English layout,
/// Eastern/Western Arabic numerals, custom font loading, kinetic animation presets,
/// SRT subtitle import/export, and high-DPI burn-in for both preview and exported video.
public final class TextAndArabicEngine: @unchecked Sendable {

    public static let recommendedArabicFonts: [(displayName: String, postScriptName: String)] = [
        ("Geeza Pro Bold (العربية)", "GeezaPro-Bold"),
        ("Geeza Pro Regular", "GeezaPro"),
        ("Damascus Bold (دمشق)", "DamascusBold"),
        ("Damascus SemiBold", "DamascusSemiBold"),
        ("Al Nile Bold (النيل)", "AlNile-Bold"),
        ("Diwan Kufi (كوفي)", "DiwanKufi"),
        ("SF Pro Display Bold", "SFProDisplay-Bold"),
        ("Avenir Next Heavy", "AvenirNext-Heavy")
    ]

    public init() {}

    // MARK: - Arabic Detection, BiDi & Numeral Conversion

    public static func containsArabic(_ text: String) -> Bool {
        for scalar in text.unicodeScalars {
            let v = scalar.value
            if (0x0600...0x06FF).contains(v) || (0x0750...0x077F).contains(v) ||
               (0x08A0...0x08FF).contains(v) || (0xFB50...0xFDFF).contains(v) ||
               (0xFE70...0xFEFF).contains(v) {
                return true
            }
        }
        return false
    }

    public static func formatNumerals(_ text: String, style: NumeralFormatStyle) -> String {
        switch style {
        case .preserve:
            return text
        case .easternArabic:
            let map: [Character: Character] = [
                "0": "٠", "1": "١", "2": "٢", "3": "٣", "4": "٤",
                "5": "٥", "6": "٦", "7": "٧", "8": "٨", "9": "٩"
            ]
            return String(text.map { map[$0] ?? $0 })
        case .westernArabic:
            let map: [Character: Character] = [
                "٠": "0", "١": "1", "٢": "2", "٣": "3", "٤": "4",
                "٥": "5", "٦": "6", "٧": "7", "٨": "8", "٩": "9"
            ]
            return String(text.map { map[$0] ?? $0 })
        }
    }

    public static func resolvedWritingDirection(for text: String, mode: TextWritingDirection) -> NSWritingDirection {
        switch mode {
        case .rightToLeft: return .rightToLeft
        case .leftToRight: return .leftToRight
        case .auto: return containsArabic(text) ? .rightToLeft : .leftToRight
        }
    }

    // MARK: - Custom Font Registration (.ttf / .otf)

    public static func registerCustomFont(at url: URL) -> String? {
        var error: Unmanaged<CFError>?
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, &error)
        guard let provider = CGDataProvider(url: url as CFURL),
              let cgFont = CGFont(provider),
              let psName = cgFont.postScriptName as String? else {
            return nil
        }
        return psName
    }

    // MARK: - Render Animated Text Layer (Arabic + English + BiDi)

    public func renderTextLayer(_ layer: TextLayer, canvasSize: CGSize, localTime: Double) -> CIImage? {
        let width = max(64, Int(canvasSize.width))
        let height = max(64, Int(canvasSize.height))
        let formatted = Self.formatNumerals(layer.text, style: layer.numeralStyle)
        guard !formatted.isEmpty else { return nil }

        // Evaluate kinetic animation progress [0...1]
        let animProgress = max(0.0, min(1.0, localTime / max(0.05, layer.animationDuration)))
        let eased = KeyframeEvaluator.evaluateEasing(t: animProgress, easing: .easeOut, bezier: EasingType.easeOut.defaultControlPoints)

        // For typewriter preset, reveal by extended grapheme clusters so Arabic connected letters stay intact
        var displayString = formatted
        if layer.animationPreset == .typewriter {
            let count = max(1, Int(ceil(Double(formatted.count) * eased)))
            displayString = String(formatted.prefix(count))
        }

        let font = resolveFont(name: layer.fontName, size: CGFloat(layer.fontSize))
        let paragraph = NSMutableParagraphStyle()
        paragraph.baseWritingDirection = Self.resolvedWritingDirection(for: displayString, mode: layer.direction)
        paragraph.lineSpacing = CGFloat(layer.lineSpacing)
        switch layer.alignment {
        case .leading: paragraph.alignment = paragraph.baseWritingDirection == .rightToLeft ? .right : .left
        case .trailing: paragraph.alignment = paragraph.baseWritingDirection == .rightToLeft ? .left : .right
        case .center: paragraph.alignment = .center
        case .natural: paragraph.alignment = .natural
        }

        // CRITICAL FOR ARABIC SHAPING: Never apply positive tracking/kerning to connected Arabic scripts,
        // as separating glyphs breaks Arabic cursive ligatures! Only apply letterSpacing for non-Arabic text.
        let safeKern: CGFloat = Self.containsArabic(displayString) ? 0.0 : CGFloat(layer.letterSpacing)

        var attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .paragraphStyle: paragraph,
            .foregroundColor: UIColor(red: layer.fillColor.r, green: layer.fillColor.g, blue: layer.fillColor.b, alpha: layer.fillColor.a),
            .kern: safeKern,
            .ligature: 2 // Enable full Arabic contextual ligatures
        ]

        if layer.outlineEnabled && layer.outlineWidth > 0 {
            attributes[.strokeColor] = UIColor(red: layer.outlineColor.r, green: layer.outlineColor.g, blue: layer.outlineColor.b, alpha: layer.outlineColor.a)
            attributes[.strokeWidth] = NSNumber(value: -layer.outlineWidth) // Negative value keeps fill + stroke
        }

        let attrString = NSAttributedString(string: displayString, attributes: attributes)

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        ctx.setAllowsAntialiasing(true)
        ctx.setShouldAntialias(true)
        ctx.setAllowsFontSmoothing(true)

        // Compute animation transform
        var animAlpha = CGFloat(1.0)
        var offsetY: CGFloat = 0
        var offsetX: CGFloat = 0
        var scale: CGFloat = 1.0

        switch layer.animationPreset {
        case .none, .typewriter:
            break
        case .cinematicFadeUp:
            animAlpha = CGFloat(eased)
            offsetY = CGFloat((1.0 - eased) * -45.0)
        case .kineticBounce:
            let spring = KeyframeEvaluator.evaluateEasing(t: animProgress, easing: .spring, bezier: EasingType.spring.defaultControlPoints)
            scale = CGFloat(0.2 + 0.8 * spring)
            animAlpha = CGFloat(min(1.0, animProgress * 3.0))
        case .arabicCalligraphyReveal, .maskWipeReveal:
            // Clip horizontally from right-to-left for Arabic, or left-to-right for English
            let isRTL = paragraph.baseWritingDirection == .rightToLeft
            let revealW = CGFloat(width) * CGFloat(eased)
            let clipX = isRTL ? (CGFloat(width) - revealW) : 0
            ctx.clip(to: CGRect(x: clipX, y: 0, width: revealW, height: CGFloat(height)))
        case .neonFlicker:
            let flicker = sin(localTime * 42.0) > -0.35 ? 1.0 : 0.35
            animAlpha = CGFloat(min(1.0, animProgress * 2.0) * flicker)
        case .slideFromEdge:
            let dir: CGFloat = paragraph.baseWritingDirection == .rightToLeft ? 1.0 : -1.0
            offsetX = dir * CGFloat(1.0 - eased) * CGFloat(width) * 0.35
            animAlpha = CGFloat(eased)
        case .scalePop3D:
            scale = CGFloat(0.6 + 0.4 * eased)
            animAlpha = CGFloat(eased)
        }

        ctx.setAlpha(animAlpha)
        ctx.translateBy(x: CGFloat(width) * 0.5 + offsetX, y: CGFloat(height) * 0.5 + offsetY)
        ctx.scaleBy(x: scale, y: scale)
        ctx.translateBy(x: -CGFloat(width) * 0.5, y: -CGFloat(height) * 0.5)

        // CoreText CTFramesetter handles full Unicode BiDi & Arabic glyph shaping natively
        let framesetter = CTFramesetterCreateWithAttributedString(attrString as CFAttributedString)
        let maxLayoutSize = CGSize(width: CGFloat(width) * 0.88, height: CGFloat(height) * 0.82)
        let measured = CTFramesetterSuggestFrameSizeWithConstraints(
            framesetter,
            CFRangeMake(0, 0),
            nil,
            maxLayoutSize,
            nil
        )
        let drawRect = CGRect(
            x: (CGFloat(width) - maxLayoutSize.width) * 0.5,
            y: (CGFloat(height) - measured.height) * 0.5,
            width: maxLayoutSize.width,
            height: max(measured.height + 16, 40)
        )

        // Optional Background Pill
        if layer.backgroundPillEnabled {
            let pillRect = CGRect(
                x: (CGFloat(width) - measured.width) * 0.5 - 24,
                y: drawRect.minY - 12,
                width: measured.width + 48,
                height: measured.height + 24
            )
            let pillPath = CGPath(roundedRect: pillRect, cornerWidth: 16, cornerHeight: 16, transform: nil)
            ctx.setFillColor(CGColor(
                red: layer.backgroundPillColor.r,
                green: layer.backgroundPillColor.g,
                blue: layer.backgroundPillColor.b,
                alpha: layer.backgroundPillColor.a
            ))
            ctx.addPath(pillPath)
            ctx.fillPath()
        }

        // Shadow or Glow
        if layer.glowEnabled {
            ctx.setShadow(
                offset: .zero,
                blur: CGFloat(layer.glowRadius),
                color: CGColor(red: layer.glowColor.r, green: layer.glowColor.g, blue: layer.glowColor.b, alpha: 0.95)
            )
        } else if layer.shadowEnabled {
            ctx.setShadow(
                offset: CGSize(width: layer.shadowOffsetX, height: -layer.shadowOffsetY),
                blur: CGFloat(layer.shadowRadius),
                color: CGColor(red: layer.shadowColor.r, green: layer.shadowColor.g, blue: layer.shadowColor.b, alpha: layer.shadowColor.a)
            )
        }

        let path = CGPath(rect: drawRect, transform: nil)
        let ctFrame = CTFramesetterCreateFrame(framesetter, CFRangeMake(0, 0), path, nil)
        CTFrameDraw(ctFrame, ctx)

        guard let cgImage = ctx.makeImage() else { return nil }
        var output = CIImage(cgImage: cgImage)

        // Optional Gradient Text Fill (multiplies gradient over rendered text alpha mask)
        if layer.useGradient,
           let gradFilter = CIFilter(name: "CILinearGradient") {
            let rad = layer.gradientAngle * .pi / 180.0
            let cx = canvasSize.width * 0.5
            let cy = canvasSize.height * 0.5
            let span = min(canvasSize.width, canvasSize.height) * 0.35
            gradFilter.setValue(CIVector(x: cx - cos(rad) * span, y: cy - sin(rad) * span), forKey: "inputPoint0")
            gradFilter.setValue(CIVector(x: cx + cos(rad) * span, y: cy + sin(rad) * span), forKey: "inputPoint1")
            gradFilter.setValue(CIColor(red: layer.fillColor.r, green: layer.fillColor.g, blue: layer.fillColor.b, alpha: 1.0), forKey: "inputColor0")
            gradFilter.setValue(CIColor(red: layer.gradientEndColor.r, green: layer.gradientEndColor.g, blue: layer.gradientEndColor.b, alpha: 1.0), forKey: "inputColor1")
            if let grad = gradFilter.outputImage?.cropped(to: CGRect(origin: .zero, size: canvasSize)),
               let maskFilter = CIFilter(name: "CISourceInCompositing") {
                maskFilter.setValue(grad, forKey: kCIInputImageKey)
                maskFilter.setValue(output, forKey: kCIInputBackgroundImageKey)
                if let gradientText = maskFilter.outputImage {
                    output = gradientText
                }
            }
        }

        return output
    }

    // MARK: - Render Subtitle Cue (Arabic / English Burn-In)

    public func renderSubtitle(
        cue: SubtitleCue,
        style: SubtitleStyle,
        canvasSize: CGSize,
        currentTime: Double
    ) -> CIImage? {
        var textLayer = TextLayer(
            text: cue.text,
            fontName: style.fontName,
            fontSize: style.fontSize,
            direction: style.direction,
            alignment: .center,
            numeralStyle: style.numeralStyle,
            fillColor: style.textColor,
            outlineEnabled: style.outlineWidth > 0,
            outlineColor: style.outlineColor,
            outlineWidth: style.outlineWidth,
            shadowEnabled: true,
            backgroundPillEnabled: style.backgroundColor.a > 0.01,
            backgroundPillColor: style.backgroundColor,
            animationPreset: .none
        )
        textLayer.lineSpacing = 6
        guard let rendered = renderTextLayer(textLayer, canvasSize: canvasSize, localTime: currentTime - cue.startTime) else {
            return nil
        }
        // Position vertically according to subtitleStyle.verticalOffsetNormalized (0 = top, 1 = bottom)
        let targetYOffset = (0.5 - style.verticalOffsetNormalized) * Double(canvasSize.height)
        return rendered.transformed(by: CGAffineTransform(translationX: 0, y: CGFloat(targetYOffset)))
    }

    // MARK: - SRT Subtitle Parser & Exporter (Full UTF-8 Arabic Support)

    public static func parseSRT(_ content: String, languageCode: String = "ar") -> [SubtitleCue] {
        let normalized = content.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .replacingOccurrences(of: "\u{FEFF}", with: "") // Strip UTF-8 BOM
        let blocks = normalized.components(separatedBy: "\n\n")
        var cues: [SubtitleCue] = []

        for block in blocks {
            let lines = block.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            guard lines.count >= 2 else { continue }

            let timingLineIndex = lines[0].contains("-->") ? 0 : 1
            guard timingLineIndex < lines.count else { continue }
            let timingParts = lines[timingLineIndex].components(separatedBy: "-->")
            guard timingParts.count == 2,
                  let start = parseSRTTimestamp(timingParts[0]),
                  let end = parseSRTTimestamp(timingParts[1]) else { continue }

            let textLines = lines.dropFirst(timingLineIndex + 1)
            let subtitleText = textLines.joined(separator: "\n")
            guard !subtitleText.isEmpty else { continue }

            let detectedLang = containsArabic(subtitleText) ? "ar" : languageCode
            cues.append(SubtitleCue(
                index: cues.count + 1,
                startTime: start,
                endTime: max(start + 0.1, end),
                text: subtitleText,
                languageCode: detectedLang
            ))
        }
        return cues
    }

    public static func exportSRT(cues: [SubtitleCue]) -> String {
        let sorted = cues.sorted { $0.startTime < $1.startTime }
        return sorted.enumerated().map { idx, cue in
            """
            \(idx + 1)
            \(formatSRTTimestamp(cue.startTime)) --> \(formatSRTTimestamp(cue.endTime))
            \(cue.text)
            """
        }.joined(separator: "\n\n") + "\n"
    }

    private static func parseSRTTimestamp(_ raw: String) -> Double? {
        let cleaned = raw.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        let parts = cleaned.components(separatedBy: ":")
        guard parts.count == 3,
              let h = Double(parts[0]),
              let m = Double(parts[1]),
              let s = Double(parts[2]) else { return nil }
        return h * 3600.0 + m * 60.0 + s
    }

    private static func formatSRTTimestamp(_ seconds: Double) -> String {
        let clamped = max(0, seconds)
        let hours = Int(clamped) / 3600
        let minutes = (Int(clamped) % 3600) / 60
        let secs = Int(clamped) % 60
        let millis = Int(((clamped - floor(clamped)) * 1000.0).rounded()) % 1000
        return String(format: "%02d:%02d:%02d,%03d", hours, minutes, secs, millis)
    }

    private func resolveFont(name: String, size: CGFloat) -> UIFont {
        if let f = UIFont(name: name, size: size) {
            return f
        }
        return UIFont.systemFont(ofSize: size, weight: .bold)
    }
}
