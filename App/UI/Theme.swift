import SwiftUI
import UIKit

enum Theme {
    /// أزرق بترولي عميق (نص وأيقونات)
    static let accent = Color(uiColor: UIColor { t in
        t.userInterfaceStyle == .dark ? UIColor(red: 0.45, green: 0.78, blue: 0.84, alpha: 1) : UIColor(red: 0.03, green: 0.29, blue: 0.35, alpha: 1)
    })
    /// تعبئة الأزرار الرئيسية (يبقى النص عليها أبيض)
    static let fill = Color(uiColor: UIColor { t in
        t.userInterfaceStyle == .dark ? UIColor(red: 0.10, green: 0.45, blue: 0.53, alpha: 1) : UIColor(red: 0.03, green: 0.29, blue: 0.35, alpha: 1)
    })
    /// لمسة نعناع للإنجاز
    static let mint = Color(uiColor: UIColor { t in
        t.userInterfaceStyle == .dark ? UIColor(red: 0.45, green: 0.88, blue: 0.72, alpha: 1) : UIColor(red: 0.10, green: 0.56, blue: 0.43, alpha: 1)
    })
    static let mintSoft = Color(uiColor: UIColor { t in
        t.userInterfaceStyle == .dark ? UIColor(red: 0.45, green: 0.88, blue: 0.72, alpha: 0.18) : UIColor(red: 0.10, green: 0.56, blue: 0.43, alpha: 0.12)
    })
    static let background = Color(uiColor: .systemGroupedBackground)
    static let card = Color(uiColor: .secondarySystemGroupedBackground)
    static let field = Color(uiColor: .tertiarySystemGroupedBackground)
    static let radius: CGFloat = 18
}

/// يضيف علامة اتجاه من اليمين لليسار حتى تُعرض جمل عربية فيها كلمات إنجليزية بشكل صحيح.
func rtl(_ s: String) -> String { "\u{200F}" + s }

extension View {
    func card(padding: CGFloat = 16) -> some View {
        self.padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
    }
    /// حقل إدخال إنجليزي: من اليسار لليمين
    func englishField() -> some View {
        self.environment(\.layoutDirection, .leftToRight)
            .multilineTextAlignment(.leading)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled(true)
    }
    func fieldBackground() -> some View {
        self.padding(.horizontal, 12).padding(.vertical, 10)
            .background(Theme.field, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

/// نص إنجليزي (سؤال، رابط) باتجاهه الطبيعي.
struct EnglishText: View {
    let text: String
    var font: Font = .body
    var body: some View {
        Text(verbatim: text)
            .font(font)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .environment(\.layoutDirection, .leftToRight)
            .textSelection(.enabled)
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    var mint = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.app(.headline, bold: true))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background((mint ? Theme.mint.opacity(0.95) : Theme.fill), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .opacity(configuration.isPressed ? 0.85 : 1)
    }
}

struct SoftButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.app(.subheadline, bold: true))
            .foregroundStyle(Theme.accent)
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .background(Theme.accent.opacity(0.10), in: Capsule())
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

struct SkillBadge: View {
    let skill: Skill
    var body: some View {
        Label(skill.arabicName, systemImage: skill.symbol)
            .font(.app(.caption, bold: true))
            .foregroundStyle(Theme.accent)
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(Theme.accent.opacity(0.10), in: Capsule())
    }
}

struct StatusMark: View {
    let status: TaskStatus
    var body: some View {
        switch status {
        case .done: Label("مكتملة", systemImage: "checkmark.circle.fill").foregroundStyle(Theme.mint)
        case .inProgress: Label("جارية", systemImage: "circle.lefthalf.filled").foregroundStyle(Theme.accent)
        case .deferred: Label("مؤجلة", systemImage: "clock.arrow.circlepath").foregroundStyle(.orange)
        case .notStarted: Label("لم تبدأ", systemImage: "circle").foregroundStyle(.secondary)
        }
    }
}

struct Toast: ViewModifier {
    @Binding var text: String?
    func body(content: Content) -> some View {
        content.overlay(alignment: .bottom) {
            if let t = text {
                Text(t)
                    .font(.app(.subheadline, bold: true))
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(.regularMaterial, in: Capsule())
                    .padding(.bottom, 24)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .onAppear {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { withAnimation { text = nil } }
                    }
                    .accessibilityAddTraits(.isStaticText)
            }
        }
        .animation(.easeInOut, value: text)
    }
}
extension View { func toast(_ text: Binding<String?>) -> some View { modifier(Toast(text: text)) } }

/// زر نسخ إلى الحافظة.
func copyToPasteboard(_ s: String) { UIPasteboard.general.string = s }

func dateText(_ d: Date, time: Bool = false) -> String {
    let f = DateFormatter()
    f.locale = Locale(identifier: "ar")
    f.dateStyle = .medium
    f.timeStyle = time ? .short : .none
    return f.string(from: d)
}

func ar(_ n: Int) -> String { ArabicFormat.digitsAr(n) }
