import SwiftUI
import AVFoundation

// MARK: - الصوت المحلي

final class AudioService: NSObject, ObservableObject, AVAudioRecorderDelegate, AVAudioPlayerDelegate {
    @Published var isRecording = false
    @Published var playingFile: String?
    @Published var permissionDenied = false
    @Published var message: String?
    private var recorder: AVAudioRecorder?
    private var player: AVAudioPlayer?
    private(set) var currentFile: String?

    /// يُطلب الإذن عند ضغط التسجيل فقط.
    func startRecording(into directory: URL, fileName: String, completion: @escaping (Bool) -> Void) {
        stopPlayback()
        AVAudioApplication.requestRecordPermission { granted in
            DispatchQueue.main.async {
                guard granted else {
                    self.permissionDenied = true
                    self.message = "لم يُسمح بالميكروفون. فعّليه من الإعدادات ← الخصوصية ← الميكروفون، أو سجّلي في المذكرات الصوتية وأضيفي ملاحظة بذلك."
                    completion(false)
                    return
                }
                self.permissionDenied = false
                do {
                    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                    let session = AVAudioSession.sharedInstance()
                    try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
                    try session.setActive(true)
                    let url = directory.appendingPathComponent(fileName)
                    let settings: [String: Any] = [
                        AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
                        AVSampleRateKey: 22050,
                        AVNumberOfChannelsKey: 1,
                        AVEncoderAudioQualityKey: AVAudioQuality.medium.rawValue,
                    ]
                    let r = try AVAudioRecorder(url: url, settings: settings)
                    r.delegate = self
                    guard r.record() else { throw CocoaError(.fileWriteUnknown) }
                    self.recorder = r
                    self.currentFile = fileName
                    self.isRecording = true
                    self.message = nil
                    completion(true)
                } catch {
                    self.message = "تعذّر بدء التسجيل: \(error.localizedDescription). يمكنك التسجيل في المذكرات الصوتية وإضافة ملاحظة."
                    completion(false)
                }
            }
        }
    }

    @discardableResult
    func stopRecording() -> String? {
        guard let r = recorder else { return nil }
        r.stop()
        recorder = nil
        isRecording = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        let f = currentFile
        currentFile = nil
        return f
    }

    func play(_ url: URL, name: String) {
        stopPlayback()
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default)
            try session.setActive(true)
            let p = try AVAudioPlayer(contentsOf: url)
            p.delegate = self
            p.play()
            player = p
            playingFile = name
        } catch { message = "تعذّر تشغيل التسجيل." }
    }

    func stopPlayback() {
        player?.stop(); player = nil; playingFile = nil
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        DispatchQueue.main.async { self.playingFile = nil }
    }
}

// MARK: - مؤقت المراحل

struct StageSpec: Hashable { let name: String; let seconds: Int }

struct StageTimerView: View {
    let stages: [StageSpec]
    @State private var index = 0
    @State private var remaining = 0
    @State private var running = false
    @State private var prepared = false
    @State private var ticker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(rtl("المرحلة \(ar(index + 1)) من \(ar(stages.count)): \(stages[index].name)")).font(.app(.subheadline, bold: true))
            Text(ArabicFormat.clock(Double(remaining))).font(.system(.largeTitle, design: .rounded).monospacedDigit().weight(.semibold))
                .environment(\.layoutDirection, .leftToRight)
                .accessibilityLabel("المتبقي \(remaining) ثانية")
            HStack {
                Button(running ? "إيقاف مؤقت" : "ابدئي") { running.toggle() }.buttonStyle(SoftButtonStyle())
                Button("المرحلة التالية") { next() }.buttonStyle(SoftButtonStyle()).disabled(index >= stages.count - 1)
                Button("إعادة") { reset() }.buttonStyle(SoftButtonStyle())
            }
            if stages.count > 1 {
                Text(stages.map { "\($0.name) \(ar($0.seconds / 60)) د" }.joined(separator: " · ")).font(.app(.caption)).foregroundStyle(.secondary)
            }
        }
        .onAppear { if !prepared { prepared = true; remaining = stages[0].seconds } }
        .onReceive(ticker) { _ in
            guard running else { return }
            if remaining > 0 { remaining -= 1 }
            if remaining == 0 { running = false }
        }
    }

    private func next() { if index < stages.count - 1 { index += 1; remaining = stages[index].seconds; running = false } }
    private func reset() { index = 0; remaining = stages[0].seconds; running = false }
}

// MARK: - قسم المحادثة

struct SpeakingSection: View {
    @EnvironmentObject var store: AppStore
    @StateObject private var audio = AudioService()
    let task: PlanTask
    @State private var bandText = ""
    @State private var message: String?
    @State private var deleteTarget: String?

    private var day: Int { store.engine.sessionDay(ofTask: task.id, store.progress) }
    private var isCardDay: Bool { (15...19).contains(store.catalog.baseDayOfTask[task.id] ?? 0) }
    private var stages: [StageSpec] {
        if isCardDay {
            return [StageSpec(name: "أربع كلمات", seconds: 60), StageSpec(name: "الإجابة", seconds: 120), StageSpec(name: "الاستماع للتسجيل", seconds: 120),
                    StageSpec(name: "إعادة المحاولة", seconds: 120), StageSpec(name: "سؤال النقاش وتدوين تحسين", seconds: 180)]
        }
        return [StageSpec(name: "تحضير", seconds: 60), StageSpec(name: "كلام", seconds: 120)]
    }

    var body: some View {
        VStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 12) {
                Text("التحضير والكلام").font(.app(.headline, bold: true))
                Text("الأسئلة غير الرسمية في الخطة أمثلة تدريبية. التدريب هنا على الطلاقة والترابط والمفردات والقواعد، أما النطق فيحتاج صوتًا مسموعًا.")
                    .font(.app(.footnote)).foregroundStyle(.secondary)
                StageTimerView(stages: stages)
            }.card()
            VStack(alignment: .leading, spacing: 10) {
                Text("أربع كلمات تحضيرية").font(.app(.subheadline, bold: true))
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    ForEach(0..<4, id: \.self) { i in
                        TextField("كلمة \(ar(i + 1))", text: prepBinding(i)).fieldBackground().englishField()
                    }
                }
                Text("نص إجابتي أو ملاحظتي").font(.app(.subheadline, bold: true)).padding(.top, 4)
                TextField("اكتبي ما قلتِه أو ما تريدين تحسينه", text: store.draftBinding(task.id, \.transcript), axis: .vertical)
                    .lineLimit(3...10).fieldBackground().englishField()
            }.card()
            recorderCard
            VStack(alignment: .leading, spacing: 10) {
                Text("درجة التقييم الخارجي (اختياري)").font(.app(.caption)).foregroundStyle(.secondary)
                TextField("مثل 6", text: $bandText).keyboardType(.numbersAndPunctuation).fieldBackground().englishField()
                if let m = message { Text(m).font(.app(.footnote)).foregroundStyle(.orange) }
                Button("احفظي محاولة المحادثة") { save() }.buttonStyle(SoftButtonStyle())
                Text("لا نقيّم المحادثة آليًا. قيّمي فقط ما تسمح به المادة المتاحة، وانسخي ما تريدين للمدرّب.").font(.app(.caption)).foregroundStyle(.secondary)
            }.card()
        }
        .onDisappear { stopRecordingAndAttach() ; audio.stopPlayback() }
    }

    private func prepBinding(_ i: Int) -> Binding<String> {
        Binding(
            get: { let w = store.draft(task.id).prepWords; return i < w.count ? w[i] : "" },
            set: { v in
                store.mutate { p, _, _ in
                    var d = p.drafts[task.id] ?? TaskDraft()
                    while d.prepWords.count < 4 { d.prepWords.append("") }
                    d.prepWords[i] = v
                    p.drafts[task.id] = d
                }
            })
    }

    // MARK: التسجيل

    private var recorderCard: some View {
        let recs = store.draft(task.id).recordings
        return VStack(alignment: .leading, spacing: 10) {
            Text("تسجيل صوتي محلي (اختياري)").font(.app(.headline, bold: true))
            Text("يُحفظ على هذا الجهاز فقط ولا يُرفع ولا يدخل في النسخة النصية. يُطلب إذن الميكروفون عند أول ضغطة على «سجّلي».").font(.app(.footnote)).foregroundStyle(.secondary)
            HStack {
                if audio.isRecording {
                    Button { stopRecordingAndAttach() } label: { Label("أوقفي التسجيل", systemImage: "stop.circle.fill") }
                        .buttonStyle(PrimaryButtonStyle())
                } else {
                    Button { startRecording() } label: { Label("سجّلي", systemImage: "mic.circle.fill") }
                        .buttonStyle(PrimaryButtonStyle())
                }
            }
            if let m = audio.message { Text(m).font(.app(.footnote)).foregroundStyle(.orange) }
            if audio.permissionDenied {
                Button("افتحي إعدادات التطبيق") {
                    if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
                }.buttonStyle(SoftButtonStyle())
            }
            ForEach(recs, id: \.self) { name in
                HStack {
                    Image(systemName: "waveform")
                    Text(name.replacingOccurrences(of: ".m4a", with: "")).font(.app(.caption)).lineLimit(1).environment(\.layoutDirection, .leftToRight)
                    Spacer()
                    Button { togglePlay(name) } label: {
                        Image(systemName: audio.playingFile == name ? "stop.fill" : "play.fill").frame(width: 44, height: 44)
                    }.accessibilityLabel(audio.playingFile == name ? "أوقفي التشغيل" : "شغّلي التسجيل")
                    Button(role: .destructive) { deleteTarget = name } label: {
                        Image(systemName: "trash").frame(width: 44, height: 44)
                    }.accessibilityLabel("احذفي التسجيل")
                }
            }
            Toggle("سجّلت في تطبيق المذكرات الصوتية", isOn: store.draftBinding(task.id, \.voiceMemoNote)).frame(minHeight: 44)
            Text("إن تعذّر التسجيل هنا، سجّلي في المذكرات الصوتية وفعّلي هذا الخيار. لن يصل الصوت إلى التطبيق.").font(.app(.caption)).foregroundStyle(.secondary)
        }
        .card()
        .alert("حذف التسجيل؟", isPresented: Binding(get: { deleteTarget != nil }, set: { if !$0 { deleteTarget = nil } })) {
            Button("احذفي", role: .destructive) {
                if let n = deleteTarget {
                    try? FileManager.default.removeItem(at: store.recordingURL(n))
                    store.mutate { p, _, _ in
                        var d = p.drafts[task.id] ?? TaskDraft()
                        d.recordings.removeAll { $0 == n }
                        p.drafts[task.id] = d
                    }
                }
                deleteTarget = nil
            }
            Button("إلغاء", role: .cancel) { deleteTarget = nil }
        }
    }

    private func startRecording() {
        let name = "\(task.id)-\(Int(Date().timeIntervalSince1970)).m4a"
        audio.startRecording(into: store.files.recordingsDirectory, fileName: name) { _ in }
    }

    private func stopRecordingAndAttach() {
        guard audio.isRecording, let name = audio.stopRecording() else { return }
        store.mutate { p, _, _ in
            var d = p.drafts[task.id] ?? TaskDraft()
            if !d.recordings.contains(name) { d.recordings.append(name) }
            p.drafts[task.id] = d
        }
    }

    private func togglePlay(_ name: String) {
        if audio.playingFile == name { audio.stopPlayback() }
        else { audio.play(store.recordingURL(name), name: name) }
    }

    // MARK: الحفظ

    private func save() {
        message = nil
        var band: Double?
        if !bandText.trimmingCharacters(in: .whitespaces).isEmpty {
            guard let b = NumberParsing.double(bandText), Band.isValid(b) else { message = "الدرجة بين ٠ و٩ بأنصاف الدرجات."; return }
            band = b
        }
        let d = store.draft(task.id)
        var a = store.progress.attempts.first { $0.taskID == task.id && $0.skill == .S }
            ?? Attempt(taskID: task.id, day: day, skill: .S, date: Date(), source: task.title)
        a.date = Date()
        a.bookTest = store.engine.bookTest(forTask: task.id)
        a.source = a.bookTest.map { store.engine.modelName($0) + " · مقابلة" } ?? task.title
        a.prepWords = d.prepWords.filter { !$0.isEmpty }
        a.transcript = d.transcript
        a.recordingFile = d.recordings.last
        a.voiceMemoNote = d.voiceMemoNote
        a.bandManual = band
        a.partial = a.bookTest == nil
        var ok = false
        store.mutate { p, e, now in ok = e.saveAttempt(a, &p); if ok { e.touch(task.id, now: now, &p) } }
        if ok { store.toast = "حُفظت المحاولة" } else { message = "تعذّر الحفظ." }
    }
}
