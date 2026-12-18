import SwiftUI
import UIKit
import AVFoundation
import CoreText

/// نطق بريطاني بمحرك iOS المدمج (بلا إنترنت ولا API).
final class SpeechService {
    static let shared = SpeechService()
    private let synth = AVSpeechSynthesizer()

    func speak(_ text: String) {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default)
        try? session.setActive(true)
        synth.stopSpeaking(at: .immediate)
        let u = AVSpeechUtterance(string: text)
        u.voice = AVSpeechSynthesisVoice(language: "en-GB")
        u.rate = AVSpeechUtteranceDefaultSpeechRate * 0.9
        synth.speak(u)
    }

    func stop() { synth.stopSpeaking(at: .immediate) }
}

/// خط «ثمانية»: يُسجَّل تلقائيًا إن أُضيفت ملفاته (otf/ttf) إلى التطبيق، وإلا يُستخدم خط النظام.
enum AppFont {
    static let regularName: String? = locate(bold: false)
    static let boldName: String? = locate(bold: true)

    private static var registered = false
    static func registerBundledFonts() {
        guard !registered else { return }
        registered = true
        for ext in ["otf", "ttf"] {
            for sub in [nil, "Fonts"] as [String?] {
                for url in Bundle.main.urls(forResourcesWithExtension: ext, subdirectory: sub) ?? [] {
                    CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
                }
            }
        }
    }

    private static func locate(bold: Bool) -> String? {
        registerBundledFonts()
        guard let family = UIFont.familyNames.first(where: { $0.lowercased().contains("thmanyah") || $0.contains("ثمانية") }) else { return nil }
        let names = UIFont.fontNames(forFamilyName: family)
        if bold { return names.first { $0.lowercased().contains("bold") } ?? names.first }
        return names.first { $0.lowercased().contains("regular") } ?? names.first { !$0.lowercased().contains("bold") } ?? names.first
    }

    static var isAvailable: Bool { regularName != nil }
}

extension Font {
    /// خط شاشات المفردات: «ثمانية» إن وُجد، وإلا خط النظام (يتبع Dynamic Type في الحالتين).
    static func vocab(_ size: CGFloat, relativeTo style: Font.TextStyle = .body, bold: Bool = false) -> Font {
        if let n = bold ? AppFont.boldName : AppFont.regularName { return .custom(n, size: size, relativeTo: style) }
        return .system(size: size, weight: bold ? .bold : .regular)
    }
}

extension Font {
    /// خط التطبيق كله: «ثمانية» إن وُجد، وإلا خط النظام بالمظهر نفسه. يتبع Dynamic Type.
    static func app(_ style: Font.TextStyle, bold: Bool = false) -> Font {
        if let n = bold ? AppFont.boldName : AppFont.regularName {
            let size: CGFloat
            switch style {
            case .largeTitle: size = 34
            case .title: size = 28
            case .title2: size = 22
            case .title3: size = 20
            case .headline, .body: size = 17
            case .callout: size = 16
            case .subheadline: size = 15
            case .footnote: size = 13
            case .caption: size = 12
            case .caption2: size = 11
            @unknown default: size = 17
            }
            return .custom(n, size: size, relativeTo: style)
        }
        return .system(style, design: nil, weight: bold ? .semibold : nil)
    }
}
