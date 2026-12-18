import SwiftUI

@main
struct IELTS30DApp: App {
    @StateObject private var holder = StoreHolder()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            Group {
                if let store = holder.store {
                    RootView()
                        .environmentObject(store)
                        .onChange(of: scenePhase) { _, phase in
                            if phase == .active { store.appDidBecomeActive() }
                            else { store.saveNow() }
                        }
                } else {
                    PlanErrorView(message: holder.error ?? "")
                }
            }
            .environment(\.layoutDirection, .rightToLeft)
            .environment(\.locale, Locale(identifier: "ar"))
            .tint(Theme.accent)
        }
    }
}

struct PlanErrorView: View {
    let message: String
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle").font(.largeTitle).foregroundStyle(.orange)
            Text("تعذّر تحميل خطة التدريب").font(.title3.bold())
            Text(rtl(message)).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
            Text("تأكدي أن Plan.json وVocabulary.json ضمن Copy Bundle Resources ثم أعيدي البناء.").font(.footnote).multilineTextAlignment(.center)
        }.padding(24)
    }
}
