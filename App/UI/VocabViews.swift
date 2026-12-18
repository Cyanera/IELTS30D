import SwiftUI

// MARK: - بطاقة «مفردات اليوم» في شاشة اليوم

struct VocabTodayCard: View {
    @EnvironmentObject var store: AppStore
    let day: Int

    var body: some View {
        let ve = store.vocabEngine
        let p = store.progress
        let rated = ve.ratedCount(day: day, p)
        let done = ve.isCompleted(day: day, p)
        let theme = store.vocab.day(day)?.themeAr ?? ""
        NavigationLink {
            VocabDayView(day: day)
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("مفردات اليوم", systemImage: "character.book.closed").font(.app(.headline, bold: true)).foregroundStyle(Theme.accent)
                    Spacer()
                    if done { Label("مكتملة", systemImage: "checkmark.circle.fill").font(.app(.footnote, bold: true)).foregroundStyle(Theme.mint) }
                    else { Text(ArabicFormat.minutes(VocabCatalog.minutesPerDay)).font(.app(.footnote)).foregroundStyle(.secondary) }
                }
                Text(rtl("\(theme) · ١٠ كلمات")).font(.app(.subheadline)).foregroundStyle(.secondary)
                ProgressView(value: Double(rated), total: Double(VocabCatalog.wordsPerDay)).tint(done ? Theme.mint : Theme.accent)
                HStack {
                    Text("\(ar(rated)) من ١٠").font(.app(.caption)).foregroundStyle(.secondary)
                    Spacer()
                    Text(done ? "راجعي الكلمات" : (rated == 0 ? "ابدئي" : "كمّلي")).font(.app(.subheadline, bold: true)).foregroundStyle(Theme.accent)
                    Image(systemName: "chevron.backward").font(.app(.footnote)).foregroundStyle(Theme.accent)
                }
            }
            .card()
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }
}

/// «مراجعة اليوم»: كلمات سابقة حان موعدها، مستقلة عن الكلمات العشر الجديدة.
struct VocabReviewCard: View {
    @EnvironmentObject var store: AppStore

    var body: some View {
        let due = store.vocabEngine.dueWords(now: Date(), store.progress).count
        if due > 0 {
            NavigationLink {
                VocabReviewView()
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "arrow.triangle.2.circlepath").foregroundStyle(Theme.accent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("مراجعة اليوم").font(.app(.headline, bold: true))
                        Text("\(ar(due)) كلمة حان موعد مراجعتها").font(.app(.subheadline)).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.backward").font(.app(.footnote)).foregroundStyle(.secondary)
                }
                .card()
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
        }
    }
}

// MARK: - شاشة اليوم: بطاقات وقائمة

struct VocabDayView: View {
    @EnvironmentObject var store: AppStore
    let day: Int
    @State private var mode = 0                 // 0 بطاقات، 1 قائمة
    @State private var index = 0
    @State private var revealed = false
    @State private var showCoach = false

    var body: some View {
        let ve = store.vocabEngine
        let p = store.progress
        let d = store.vocab.day(day)
        let words = d?.words ?? []
        let rated = ve.ratedCount(day: day, p)
        ScrollView {
            VStack(spacing: 16) {
                header(d, rated: rated)
                Picker("العرض", selection: $mode) {
                    Text("بطاقات").tag(0)
                    Text("قائمة").tag(1)
                }
                .pickerStyle(.segmented)
                if mode == 0, words.indices.contains(index) {
                    FlashcardView(word: words[index], revealed: $revealed)
                    HStack {
                        Button { move(-1, count: words.count) } label: { Label("السابقة", systemImage: "chevron.forward") }
                            .buttonStyle(SoftButtonStyle()).disabled(index == 0)
                        Spacer()
                        Text("\(ar(index + 1)) / \(ar(words.count))").font(.app(.footnote)).foregroundStyle(.secondary)
                        Spacer()
                        Button { move(1, count: words.count) } label: { Label("التالية", systemImage: "chevron.backward") }
                            .buttonStyle(SoftButtonStyle()).disabled(index == words.count - 1)
                    }
                } else {
                    wordList(words)
                }
                quizSection(rated: rated)
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
        }
        .background(Theme.background)
        .navigationTitle("مفردات الجلسة \(ar(day))").navigationBarTitleDisplayMode(.inline)
        .onAppear { store.mutateVocab { p, ve, now in ve.openDay(day, now: now, &p) } }
        .onDisappear { SpeechService.shared.stop() }
        .sheet(isPresented: $showCoach) {
            VocabCoachSheet(day: day).environmentObject(store).environment(\.layoutDirection, .rightToLeft)
        }
    }

    private func move(_ delta: Int, count: Int) {
        SpeechService.shared.stop()
        index = max(0, min(count - 1, index + delta))
        revealed = false
    }

    private func header(_ d: VocabDay?, rated: Int) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(rtl(d?.themeAr ?? "")).font(.app(.title3, bold: true))
                Text(verbatim: d?.theme ?? "").font(.app(.subheadline)).foregroundStyle(.secondary)
                    .environment(\.layoutDirection, .leftToRight)
                Spacer()
            }
            ProgressView(value: Double(rated), total: Double(VocabCatalog.wordsPerDay)).tint(Theme.accent)
            Text("قيّمتِ \(ar(rated)) من ١٠ كلمات · \(ArabicFormat.minutes(VocabCatalog.minutesPerDay))")
                .font(.app(.caption)).foregroundStyle(.secondary)
        }
        .card()
    }

    private func wordList(_ words: [VocabWord]) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(words.enumerated()), id: \.element.id) { i, w in
                let st = store.vocabEngine.state(w.id, store.progress)
                Button {
                    index = i; revealed = true; mode = 0
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: icon(st.knowledge)).foregroundStyle(color(st.knowledge)).frame(width: 24)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: w.en).font(.app(.body, bold: true)).environment(\.layoutDirection, .leftToRight)
                            Text(rtl(w.ar)).font(.app(.footnote)).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if st.favorite { Image(systemName: "star.fill").foregroundStyle(.yellow) }
                    }
                    .frame(minHeight: 52)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if i < words.count - 1 { Divider() }
            }
        }
        .card()
    }

    private func icon(_ k: VocabKnowledge?) -> String {
        switch k {
        case .know: return "checkmark.circle.fill"
        case .review: return "arrow.triangle.2.circlepath.circle.fill"
        case .new: return "sparkle"
        case nil: return "circle"
        }
    }
    private func color(_ k: VocabKnowledge?) -> Color {
        switch k {
        case .know: return Theme.mint
        case .review: return .orange
        case .new: return Theme.accent
        case nil: return .secondary
        }
    }

    @ViewBuilder
    private func quizSection(rated: Int) -> some View {
        let ve = store.vocabEngine
        let first = ve.firstAttempt(day: day, store.progress)
        VStack(alignment: .leading, spacing: 12) {
            if let f = first {
                Label("نتيجة محاولتك الأولى: \(ar(f.score)) من \(ar(f.total))", systemImage: "checkmark.seal.fill")
                    .font(.app(.subheadline, bold: true)).foregroundStyle(Theme.mint)
            }
            if rated == VocabCatalog.wordsPerDay {
                NavigationLink { VocabQuizView(day: day) } label: {
                    Text(first == nil ? "ابدئي اختبار اليوم" : "أعيدي الاختبار")
                }
                .buttonStyle(PrimaryButtonStyle(mint: first == nil))
            } else {
                Text("بعد تقييم الكلمات العشر يُفتح اختبار اليوم (\(ar(rated)) من ١٠).").font(.app(.footnote)).foregroundStyle(.secondary)
                Text("ابدئي اختبار اليوم").font(.app(.headline, bold: true)).foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(Color.gray.opacity(0.45), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .accessibilityHint("غير متاح قبل تقييم الكلمات العشر")
            }
            Button { showCoach = true } label: { Label("صحّح جملي مع ChatGPT", systemImage: "text.bubble") }
                .buttonStyle(SoftButtonStyle())
        }
        .card()
    }
}

// MARK: - البطاقة

struct FlashcardView: View {
    @EnvironmentObject var store: AppStore
    let word: VocabWord
    @Binding var revealed: Bool

    private var sentenceBinding: Binding<String> {
        Binding(
            get: { store.vocabEngine.state(word.id, store.progress).sentence },
            set: { v in store.mutateVocab { p, ve, _ in ve.setSentence(word.id, v, &p) } })
    }

    var body: some View {
        let st = store.vocabEngine.state(word.id, store.progress)
        VStack(spacing: 14) {
            VStack(spacing: 10) {
                HStack {
                    Button { store.mutateVocab { p, ve, _ in ve.toggleFavorite(word.id, &p) } } label: {
                        Image(systemName: st.favorite ? "star.fill" : "star").font(.app(.title3)).foregroundStyle(st.favorite ? Color.yellow : Color.secondary)
                    }
                    .frame(minWidth: 44, minHeight: 44)
                    .accessibilityLabel(st.favorite ? "إزالة من المفضلة" : "إضافة إلى المفضلة")
                    Spacer()
                    Text(word.posArabic).font(.app(.caption, bold: true)).foregroundStyle(Theme.accent)
                        .padding(.horizontal, 10).padding(.vertical, 5).background(Theme.accent.opacity(0.10), in: Capsule())
                    Spacer()
                    Button { SpeechService.shared.speak(word.en) } label: { Image(systemName: "speaker.wave.2.fill").font(.app(.title3)) }
                        .frame(minWidth: 44, minHeight: 44)
                        .accessibilityLabel("نطق الكلمة بالإنجليزية البريطانية")
                }
                Text(verbatim: word.en)
                    .font(.vocab(34, relativeTo: .largeTitle, bold: true))
                    .multilineTextAlignment(.center).minimumScaleFactor(0.6).lineLimit(2)
                    .environment(\.layoutDirection, .leftToRight)
                if !revealed {
                    Text("اضغطي على البطاقة لإظهار التفاصيل").font(.app(.footnote)).foregroundStyle(.secondary).padding(.bottom, 6)
                }
            }
            .padding(.horizontal, 12).padding(.top, 4).padding(.bottom, 8)
            .frame(maxWidth: .infinity)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
            .contentShape(Rectangle())
            .onTapGesture { withAnimation(.easeInOut(duration: 0.2)) { revealed.toggle() } }
            .accessibilityAddTraits(.isButton)
            .accessibilityHint(revealed ? "تخفي التفاصيل" : "تظهر التفاصيل")

            if revealed { details(st) }
        }
    }

    private func details(_ st: VocabWordState) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            VocabWordBody(word: word)
            VStack(alignment: .leading, spacing: 6) {
                Text("جملتي بالكلمة").font(.app(.caption)).foregroundStyle(.secondary)
                TextField("اكتبي جملة من إنشائك…", text: sentenceBinding, axis: .vertical)
                    .lineLimit(2...5).fieldBackground().englishField()
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("ما مستوى معرفتك بها؟").font(.app(.caption)).foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    ForEach(VocabKnowledge.allCases, id: \.self) { k in knowledgeButton(k, selected: st.knowledge == k) }
                }
            }
        }
        .card()
    }

    private func knowledgeButton(_ k: VocabKnowledge, selected: Bool) -> some View {
        let tint: Color = k == .know ? Theme.mint : (k == .review ? .orange : Theme.accent)
        return Button { store.mutateVocab { p, ve, now in ve.rate(word.id, k, now: now, &p) } } label: {
            Text(k.arabic).font(.app(.footnote, bold: true)).multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: 48)
                .foregroundStyle(selected ? tint : Color.primary)
                .background(selected ? tint.opacity(0.16) : Theme.field, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(selected ? tint : Color.clear, lineWidth: 1.5))
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// المعنى والمثال والترجمة والتراكيب (يُستخدم في البطاقة والمراجعة والتفاصيل).
struct VocabWordBody: View {
    let word: VocabWord
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(rtl(word.ar)).font(.vocab(24, relativeTo: .title2, bold: true)).foregroundStyle(Theme.accent)
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .top) {
                    EnglishText(text: word.example, font: .vocab(17))
                    Button { SpeechService.shared.speak(word.example) } label: { Image(systemName: "speaker.wave.2") }
                        .frame(minWidth: 44, minHeight: 44).accessibilityLabel("نطق المثال")
                }
                Text(rtl(word.exampleAr)).font(.app(.subheadline)).foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("تراكيب شائعة (Collocations)").font(.app(.caption)).foregroundStyle(.secondary)
                ForEach(word.collocations, id: \.self) { c in
                    EnglishText(text: "• " + c, font: .subheadline)
                }
            }
        }
    }
}

// MARK: - الاختبار اليومي

struct VocabQuizView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let day: Int
    @State private var items: [VocabQuizItem] = []
    @State private var index = 0
    @State private var chosen: String?
    @State private var answers: [String: String] = [:]
    @State private var result: VocabQuizAttempt?

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                if let r = result { resultView(r) }
                else if items.indices.contains(index) { question(items[index]) }
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
        }
        .background(Theme.background)
        .navigationTitle("اختبار اليوم").navigationBarTitleDisplayMode(.inline)
        .onAppear { if items.isEmpty { restart() } }
        .onDisappear { SpeechService.shared.stop() }
    }

    private func restart() {
        var g = SystemRandomNumberGenerator()
        items = store.vocab.items(day: day, using: &g)
        index = 0; chosen = nil; answers = [:]; result = nil
    }

    private func question(_ item: VocabQuizItem) -> some View {
        let q = item.question
        return VStack(alignment: .leading, spacing: 14) {
            ProgressView(value: Double(index + 1), total: Double(items.count)).tint(Theme.accent)
            Text("سؤال \(ar(index + 1)) من \(ar(items.count))").font(.app(.caption)).foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 10) {
                Text(q.kind == .meaning ? "ما معنى هذه الكلمة؟" : "اختاري الكلمة المناسبة للفراغ").font(.app(.subheadline)).foregroundStyle(.secondary)
                HStack(alignment: .top) {
                    EnglishText(text: item.prompt, font: .vocab(q.kind == .meaning ? 28 : 20, relativeTo: .title2, bold: q.kind == .meaning))
                    if q.kind == .meaning {
                        Button { SpeechService.shared.speak(item.prompt) } label: { Image(systemName: "speaker.wave.2.fill") }
                            .frame(minWidth: 44, minHeight: 44).accessibilityLabel("نطق الكلمة")
                    }
                }
            }
            .card()
            VStack(spacing: 10) {
                ForEach(item.options, id: \.wordID) { opt in optionButton(opt, q: q) }
            }
            if let c = chosen {
                VStack(alignment: .leading, spacing: 8) {
                    Label(c == q.wordID ? "إجابة صحيحة" : "إجابة خاطئة",
                          systemImage: c == q.wordID ? "checkmark.circle.fill" : "xmark.circle.fill")
                        .font(.app(.headline, bold: true)).foregroundStyle(c == q.wordID ? Theme.mint : Color.red)
                    Text(rtl(store.vocab.explanation(for: q, chosen: c))).font(.app(.subheadline))
                }
                .card()
                Button(index == items.count - 1 ? "أنهي الاختبار" : "السؤال التالي") { next() }
                    .buttonStyle(PrimaryButtonStyle())
            }
        }
    }

    private func optionButton(_ opt: VocabQuizItem.Option, q: VocabQuestion) -> some View {
        let locked = chosen != nil
        let isCorrect = opt.wordID == q.wordID
        let isChosen = chosen == opt.wordID
        let tint: Color = locked ? (isCorrect ? Theme.mint : (isChosen ? Color.red : Color.clear)) : Color.clear
        return Button { choose(opt.wordID, q) } label: {
            HStack {
                if q.kind == .meaning { Text(rtl(opt.text)).multilineTextAlignment(.leading) }
                else { Text(verbatim: opt.text).environment(\.layoutDirection, .leftToRight) }
                Spacer()
                if locked && isCorrect { Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.mint) }
                if locked && isChosen && !isCorrect { Image(systemName: "xmark.circle.fill").foregroundStyle(Color.red) }
            }
            .font(.app(.body))
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(tint, lineWidth: 2))
        }
        .buttonStyle(.plain)
        .disabled(locked)
    }

    private func choose(_ id: String, _ q: VocabQuestion) {
        chosen = id
        answers[q.id] = id
    }

    private func next() {
        if index == items.count - 1 {
            let a = answers
            var saved: VocabQuizAttempt?
            store.mutateVocab { p, ve, now in saved = ve.submitQuiz(day: day, answers: a, now: now, &p) }
            store.saveNow()
            result = saved
        } else {
            index += 1; chosen = nil
        }
    }

    private func resultView(_ r: VocabQuizAttempt) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(spacing: 6) {
                Text("\(ar(r.score)) / \(ar(r.total))").font(.system(size: 44, weight: .bold)).foregroundStyle(r.score >= 8 ? Theme.mint : Theme.accent)
                Text(r.isFirst ? "هذه محاولتك الأولى وقد حُفظت نتيجتها." : "محاولة إضافية. تبقى نتيجة محاولتك الأولى هي المحفوظة في الإحصائيات.")
                    .font(.app(.footnote)).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity).card()
            if !r.wrongWordIDs.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text(r.isFirst ? "انتقلت هذه الكلمات إلى المراجعة وسجل الأخطاء" : "كلمات أخطأتِ فيها").font(.app(.headline, bold: true))
                    ForEach(r.wrongWordIDs, id: \.self) { id in
                        if let w = store.vocab.word(id) {
                            HStack {
                                Text(verbatim: w.en).font(.app(.body, bold: true)).environment(\.layoutDirection, .leftToRight)
                                Spacer()
                                Text(rtl(w.ar)).font(.app(.footnote)).foregroundStyle(.secondary)
                            }.frame(minHeight: 36)
                        }
                    }
                }.card()
            }
            Button("أعيدي الاختبار") { restart() }.buttonStyle(SoftButtonStyle())
            Button("تم") { dismiss() }.buttonStyle(PrimaryButtonStyle(mint: true))
        }
    }
}

// MARK: - مراجعة اليوم (التكرار المتباعد)

struct VocabReviewView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var queue: [String] = []
    @State private var started = false
    @State private var index = 0
    @State private var revealed = false
    @State private var remembered = 0

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                if !started { ProgressView() }
                else if queue.isEmpty { emptyState }
                else if index >= queue.count { doneState }
                else if let w = store.vocab.word(queue[index]) { card(w) }
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
        }
        .background(Theme.background)
        .navigationTitle("مراجعة اليوم").navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if !started {
                queue = store.vocabEngine.dueWords(now: Date(), store.progress).map { $0.id }
                started = true
            }
        }
        .onDisappear { SpeechService.shared.stop() }
    }

    private var emptyState: some View {
        let next = store.vocabEngine.reviewQueue(store.progress).first.flatMap { store.vocabEngine.state($0.id, store.progress).dueDate }
        return VStack(spacing: 10) {
            Image(systemName: "checkmark.seal").font(.app(.largeTitle)).foregroundStyle(Theme.mint)
            Text("لا مراجعة مستحقة الآن").font(.app(.headline, bold: true))
            if let n = next { Text("أقرب موعد: \(n)").font(.app(.footnote)).foregroundStyle(.secondary).environment(\.layoutDirection, .leftToRight) }
        }.frame(maxWidth: .infinity).card()
    }

    private var doneState: some View {
        VStack(spacing: 12) {
            Image(systemName: "checkmark.seal.fill").font(.app(.largeTitle)).foregroundStyle(Theme.mint)
            Text("أنهيتِ مراجعة اليوم").font(.app(.headline, bold: true))
            Text("تذكّرتِ \(ar(remembered)) من \(ar(queue.count)). الكلمات التي نسيتِها تعود غدًا.").font(.app(.subheadline)).foregroundStyle(.secondary).multilineTextAlignment(.center)
            Button("تم") { dismiss() }.buttonStyle(PrimaryButtonStyle(mint: true))
        }.frame(maxWidth: .infinity).card()
    }

    private func card(_ w: VocabWord) -> some View {
        let st = store.vocabEngine.state(w.id, store.progress)
        return VStack(spacing: 14) {
            ProgressView(value: Double(index), total: Double(queue.count)).tint(Theme.accent)
            Text("\(ar(index + 1)) من \(ar(queue.count)) · المرحلة \(ar(st.stage + 1)) من ٤").font(.app(.caption)).foregroundStyle(.secondary)
            VStack(spacing: 10) {
                HStack {
                    Spacer()
                    Button { SpeechService.shared.speak(w.en) } label: { Image(systemName: "speaker.wave.2.fill").font(.app(.title3)) }
                        .frame(minWidth: 44, minHeight: 44).accessibilityLabel("نطق الكلمة")
                }
                Text(verbatim: w.en).font(.vocab(34, relativeTo: .largeTitle, bold: true)).multilineTextAlignment(.center)
                    .minimumScaleFactor(0.6).environment(\.layoutDirection, .leftToRight)
                if !revealed {
                    Text("تذكّري المعنى أولًا، ثم اضغطي لإظهار الجواب").font(.app(.footnote)).foregroundStyle(.secondary).padding(.bottom, 8)
                }
            }
            .padding(12).frame(maxWidth: .infinity)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
            .contentShape(Rectangle())
            .onTapGesture { withAnimation { revealed = true } }
            .accessibilityAddTraits(.isButton)
            if revealed {
                VocabWordBody(word: w).card()
                HStack(spacing: 10) {
                    Button { answer(w, false) } label: { Text("لم أتذكرها") }
                        .buttonStyle(SoftButtonStyle())
                    Button { answer(w, true) } label: { Text("تذكّرتها") }
                        .buttonStyle(PrimaryButtonStyle(mint: true))
                }
            }
        }
    }

    private func answer(_ w: VocabWord, _ ok: Bool) {
        SpeechService.shared.stop()
        if ok { remembered += 1 }
        store.mutateVocab { p, ve, now in ve.answerReview(w.id, remembered: ok, now: now, &p) }
        index += 1; revealed = false
    }
}

// MARK: - الصفحة الرئيسية للمفردات (من «سجلي»)

struct VocabHomeView: View {
    @EnvironmentObject var store: AppStore

    var body: some View {
        let ve = store.vocabEngine
        let p = store.progress
        let st = ve.stats(now: Date(), p)
        List {
            Section { statsGrid(st) }
            Section {
                NavigationLink { VocabReviewView() } label: {
                    HStack {
                        Label("مراجعة اليوم", systemImage: "arrow.triangle.2.circlepath")
                        Spacer()
                        Text(ar(st.dueToday)).foregroundStyle(st.dueToday > 0 ? Theme.accent : .secondary)
                    }.frame(minHeight: 48)
                }
                NavigationLink { VocabWordListView(title: "المراجعة القادمة", words: ve.reviewQueue(p), showDue: true) } label: {
                    HStack { Label("كلمات قيد المراجعة", systemImage: "list.bullet"); Spacer(); Text(ar(st.needsReview)).foregroundStyle(.secondary) }.frame(minHeight: 48)
                }
                NavigationLink { VocabWordListView(title: "المفضلة", words: ve.favorites(p), showDue: false) } label: {
                    HStack { Label("المفضلة", systemImage: "star"); Spacer(); Text(ar(st.favorites)).foregroundStyle(.secondary) }.frame(minHeight: 48)
                }
            }
            Section("القوائم الثلاثون") {
                ForEach(store.vocab.days) { d in
                    NavigationLink { VocabDayView(day: d.day) } label: { dayRow(d, ve, p) }
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("المفردات").navigationBarTitleDisplayMode(.inline)
    }

    private func statsGrid(_ st: VocabStats) -> some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                tile("المدروسة", "\(ar(st.studied)) من \(ar(st.total))")
                tile("المتقنة", ar(st.mastered))
            }
            HStack(spacing: 12) {
                tile("تحتاج مراجعة", ar(st.needsReview))
                tile("نسبة الإتقان", "\(ar(st.masteryPercent))٪")
            }
            HStack(spacing: 12) {
                tile("متوسط الاختبارات", st.averageQuizPercent.map { "\(ar($0))٪" } ?? "—")
                tile("اختبارات أُجريت", ar(st.quizzesTaken))
            }
        }
        .padding(.vertical, 4)
    }

    private func tile(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.app(.caption)).foregroundStyle(.secondary)
            Text(value).font(.app(.title3, bold: true)).foregroundStyle(Theme.accent).minimumScaleFactor(0.7).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Theme.field, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private func dayRow(_ d: VocabDay, _ ve: VocabEngine, _ p: AppProgress) -> some View {
        let rated = ve.ratedCount(day: d.day, p)
        let first = ve.firstAttempt(day: d.day, p)
        return HStack(spacing: 10) {
            Text(ar(d.day)).font(.app(.footnote, bold: true)).foregroundStyle(.secondary).frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(rtl(d.themeAr)).font(.app(.subheadline))
                Text("\(ar(rated)) من ١٠ كلمات").font(.app(.caption)).foregroundStyle(.secondary)
            }
            Spacer()
            if let f = first { Text("\(ar(f.score))/\(ar(f.total))").font(.app(.footnote, bold: true)).foregroundStyle(Theme.mint) }
            else if ve.isCompleted(day: d.day, p) { Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.mint) }
        }.frame(minHeight: 48)
    }
}

struct VocabWordListView: View {
    @EnvironmentObject var store: AppStore
    let title: String
    let words: [VocabWord]
    let showDue: Bool

    var body: some View {
        List {
            if words.isEmpty { Text("لا كلمات هنا بعد.").foregroundStyle(.secondary).frame(minHeight: 44) }
            ForEach(words) { w in
                NavigationLink { VocabWordDetailView(wordID: w.id) } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: w.en).font(.app(.body, bold: true)).environment(\.layoutDirection, .leftToRight)
                            Text(rtl(w.ar)).font(.app(.footnote)).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if showDue, let d = store.vocabEngine.state(w.id, store.progress).dueDate {
                            Text(d).font(.app(.caption)).foregroundStyle(.secondary).environment(\.layoutDirection, .leftToRight)
                        }
                    }.frame(minHeight: 48)
                }
            }
        }
        .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
    }
}

/// تفاصيل كلمة منفردة (من المفضلة أو المراجعة أو سجل الأخطاء).
struct VocabWordDetailView: View {
    @EnvironmentObject var store: AppStore
    let wordID: String

    var body: some View {
        ScrollView {
            if let w = store.vocab.word(wordID) {
                let st = store.vocabEngine.state(wordID, store.progress)
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text(verbatim: w.en).font(.vocab(32, relativeTo: .largeTitle, bold: true)).environment(\.layoutDirection, .leftToRight)
                        Text(w.posArabic).font(.app(.caption)).foregroundStyle(.secondary)
                        Spacer()
                        Button { SpeechService.shared.speak(w.en) } label: { Image(systemName: "speaker.wave.2.fill") }
                            .frame(minWidth: 44, minHeight: 44).accessibilityLabel("نطق الكلمة")
                        Button { store.mutateVocab { p, ve, _ in ve.toggleFavorite(wordID, &p) } } label: {
                            Image(systemName: st.favorite ? "star.fill" : "star").foregroundStyle(st.favorite ? Color.yellow : Color.secondary)
                        }
                        .frame(minWidth: 44, minHeight: 44).accessibilityLabel(st.favorite ? "إزالة من المفضلة" : "إضافة إلى المفضلة")
                    }
                    VocabWordBody(word: w).card()
                    if !st.sentence.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("جملتي").font(.app(.caption)).foregroundStyle(.secondary)
                            EnglishText(text: st.sentence)
                        }.card()
                    }
                }
                .padding(16)
            }
        }
        .background(Theme.background)
        .navigationTitle("الكلمة").navigationBarTitleDisplayMode(.inline)
        .onDisappear { SpeechService.shared.stop() }
    }
}

// MARK: - «صحّح جملي مع ChatGPT»

struct VocabCoachSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let day: Int
    @State private var text = ""
    @State private var copied = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("تُنسخ إلى الحافظة فقط، وتلصقينها بنفسك في ChatGPT. لا إرسال تلقائي، ولا تدخل ملاحظاتك الخاصة.")
                        .font(.app(.subheadline)).foregroundStyle(.secondary)
                    Text("معاينة قابلة للتحرير").font(.app(.caption)).foregroundStyle(.secondary)
                    TextEditor(text: $text)
                        .scrollContentBackground(.hidden)
                        .padding(10).frame(minHeight: 340)
                        .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    Button {
                        copyToPasteboard(text); copied = true; store.toast = "تم النسخ"
                    } label: { Label(copied ? "تم النسخ" : "انسخي", systemImage: copied ? "checkmark" : "doc.on.doc") }
                        .buttonStyle(PrimaryButtonStyle(mint: copied))
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.background)
            .navigationTitle("صحّح جملي").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("إغلاق") { dismiss() } } }
            .onAppear { regenerate() }
        }
    }

    private func regenerate() {
        guard let d = store.vocab.day(day) else { return }
        var sentences: [String: String] = [:]
        for w in d.words { sentences[w.id] = store.vocabEngine.state(w.id, store.progress).sentence }
        text = Coach.vocabCorrectionRequest(day: day, theme: d.themeAr, words: d.words, sentences: sentences)
    }
}
