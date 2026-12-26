import SwiftUI
import AVFoundation

// unghiul din articulatia b; se numara ciclul sus > jos > sus
struct AIMove: Identifiable {
    let id: String; let joints: String; let low: Double; let high: Double; let hint: String
    static let all = [
        AIMove(id: "Genuflexiuni", joints: "knee", low: 105, high: 155, hint: "Stai lateral, sa se vada tot corpul"),
        AIMove(id: "Fandari", joints: "knee", low: 110, high: 155, hint: "Stai lateral, sa se vada picioarele"),
        AIMove(id: "Genuflexiuni sumo", joints: "knee", low: 115, high: 155, hint: "Lateral sau usor in diagonala"),
        AIMove(id: "Abdomene", joints: "hip", low: 90, high: 125, hint: "Telefonul lateral, jos"),
        AIMove(id: "Ridicari de picioare", joints: "hip", low: 110, high: 155, hint: "Telefonul lateral, jos"),
        AIMove(id: "Pod fesier", joints: "bridge", low: 20, high: 50, hint: "Telefonul lateral, jos"),
        AIMove(id: "Genunchii sus", joints: "hip", low: 110, high: 155, hint: "Stai lateral"),
        AIMove(id: "Flexii biceps", joints: "elbow", low: 60, high: 150, hint: "Stai lateral"),
        AIMove(id: "Presa umeri", joints: "press", low: 25, high: 90, hint: "Cu fata la telefon"),
        AIMove(id: "Dips pe scaun", joints: "elbow", low: 100, high: 150, hint: "Stai lateral"),
        AIMove(id: "Jumping jacks", joints: "arm", low: 50, high: 140, hint: "Cu fata la telefon, tot corpul"),
        AIMove(id: "Ridicari laterale", joints: "arm", low: 105, high: 150, hint: "Cu fata la telefon")
    ]
    func angle(_ p: [Joint: CGPoint]) -> Double? {
        let triples: [(Joint, Joint, Joint)]
        switch joints {
        case "knee": triples = [(.leftHip, .leftKnee, .leftAnkle), (.rightHip, .rightKnee, .rightAnkle)]
        case "hip", "bridge": triples = [(.leftShoulder, .leftHip, .leftKnee), (.rightShoulder, .rightHip, .rightKnee)]
        case "elbow", "press": triples = [(.leftShoulder, .leftElbow, .leftWrist), (.rightShoulder, .rightElbow, .rightWrist)]
        default: triples = [(.leftHip, .leftShoulder, .leftWrist), (.rightHip, .rightShoulder, .rightWrist)]
        }
        let values: [Double] = triples.compactMap { t in
            guard let a = p[t.0], let b = p[t.1], let c = p[t.2] else { return nil }
            var d = Double(abs(atan2(a.y - b.y, a.x - b.x) - atan2(c.y - b.y, c.x - b.x))) * 180 / Double.pi
            if d > 180 { d = 360 - d }
            return d
        }
        guard let v = values.min() else { return nil }
        return ["arm", "press", "bridge"].contains(joints) ? 180 - v : v
    }

    // verificari simple de tehnica
    func mistake(_ p: [Joint: CGPoint]) -> String? {
        func lean(_ a: Joint, _ b: Joint) -> Double? {
            guard let x = p[a], let y = p[b] else { return nil }
            return Double(atan2(abs(x.x - y.x), abs(x.y - y.y))) * 180 / Double.pi
        }
        func uneven() -> Bool {
            guard let l = p[.leftWrist], let r = p[.rightWrist], let a = p[.leftShoulder], let b = p[.rightShoulder] else { return false }
            return abs(l.y - r.y) > abs(a.x - b.x) * 0.5
        }
        switch id {
        case "Genuflexiuni": return (lean(.leftShoulder, .leftHip) ?? 0) > 55 ? "Tine pieptul sus" : nil
        case "Fandari": return (lean(.leftShoulder, .leftHip) ?? 0) > 30 ? "Tine trunchiul drept" : nil
        case "Flexii biceps": return (lean(.leftShoulder, .leftElbow) ?? 0) > 35 ? "Cotul lipit de corp" : nil
        case "Presa umeri", "Jumping jacks", "Ridicari laterale": return uneven() ? "Ridica ambele brate egal" : nil
        default: return nil
        }
    }
}

final class Tracker {
    var smooth: Double?, frames = 0, seenHigh = false, seenLow = false
    let voice = AVSpeechSynthesizer()
    var dipped = false, flaw: String?, good = 0, shallow = 0, started = Date()
    func say(_ t: String) {
        let u = AVSpeechUtterance(string: t)
        u.voice = AVSpeechSynthesisVoice(language: "ro-RO")
        voice.speak(u)
    }
    func feed(_ p: [Joint: CGPoint], _ m: AIMove, _ model: Counter) {
        guard let raw = m.angle(p) else { model.status = m.hint; frames = 0; return }
        let v = smooth.map { $0 * 0.5 + raw * 0.5 } ?? raw
        smooth = v
        let wantLow = seenHigh && !seenLow
        frames = (wantLow ? v < m.low : v > m.high) ? frames + 1 : 0
        model.depth = min(max((m.high - v) / (m.high - m.low), 0), 1)
        model.status = flaw ?? m.hint
        if seenHigh {
            if flaw == nil, v < m.high - 10, let w = m.mistake(p) { flaw = w; say(w) }
            if wantLow && v < m.high - (m.high - m.low) * 0.4 { if !dipped { dipped = true; started = Date() } }
            if wantLow && dipped && v > m.high { dipped = false; shallow += 1; say("Miscare completa") }
        }
        guard frames >= 2 else { return }
        frames = 0
        if wantLow { seenLow = true; return }
        if seenLow {
            model.count += 1
            if flaw == nil && Date().timeIntervalSince(started) < 0.7 { flaw = "Mai incet"; say("Mai incet") }
            if flaw == nil { good += 1 }
            say("\(model.count)")
            flaw = nil
            dipped = false
        }
        seenHigh = true
        seenLow = false
    }
}

struct AICounterView: View {
    let move: AIMove
    @EnvironmentObject var s: Store
    @Environment(\.dismiss) private var dismiss
    @StateObject private var model = Counter()
    @State private var tracker = Tracker()
    @State private var summary = false
    private let bones: [(Joint, Joint)] = [(.leftShoulder, .rightShoulder), (.leftShoulder, .leftElbow), (.leftElbow, .leftWrist), (.rightShoulder, .rightElbow), (.rightElbow, .rightWrist), (.leftShoulder, .leftHip), (.rightShoulder, .rightHip), (.leftHip, .leftKnee), (.leftKnee, .leftAnkle), (.rightHip, .rightKnee), (.rightKnee, .rightAnkle)]
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            CameraView(session: model.session).ignoresSafeArea()
            Canvas { c, size in
                let f = model.frameSize
                let k = max(size.width / f.width, size.height / f.height)
                func map(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x * k + (size.width - f.width * k) / 2, y: p.y * k + (size.height - f.height * k) / 2) }
                var path = Path()
                for (a, b) in bones {
                    if let p = model.points[a], let q = model.points[b] { path.move(to: map(p)); path.addLine(to: map(q)) }
                }
                c.stroke(path, with: .color(.green), lineWidth: 4)
            }.ignoresSafeArea()
            VStack {
                Text(move.id).font(.title.bold())
                Text("\(model.count)").font(.system(size: 120, weight: .heavy)).contentTransition(.numericText())
                Spacer()
                ProgressView(value: model.depth).tint(.orange).scaleEffect(y: 3)
                Text(model.status).padding().background(.black.opacity(0.6), in: Capsule())
                Button("Gata") { if model.count > 0 { summary = true } else { finish() } }.buttonStyle(.borderedProminent).controlSize(.large)
            }.foregroundStyle(.white).padding()
        }
        .overlay(alignment: .topTrailing) { MuscleMap(on: musclesFor(move.id)).scaleEffect(0.4, anchor: .topTrailing).allowsHitTesting(false) }
        .alert("Seria ta", isPresented: $summary) { Button("Salveaza") { finish() } } message: {
            Text("\(model.count) repetari, \(tracker.good) curate (\(tracker.good * 100 / max(model.count, 1))%). Incomplete, nenumarate: \(tracker.shallow).")
        }
        .onAppear {
            let t = tracker, m = move
            model.custom = { [weak model] p in if let model { t.feed(p, m, model) } }
            UIApplication.shared.isIdleTimerDisabled = true
            model.start()
        }
        .onDisappear { model.stop(); UIApplication.shared.isIdleTimerDisabled = false }
    }
    func finish() {
        if model.count > 0 {
            var totals = (UserDefaults.standard.dictionary(forKey: "home") as? [String: Int]) ?? [:]
            totals[move.id, default: 0] += model.count
            UserDefaults.standard.set(totals, forKey: "home")
            s.data.done.append(dayKey())
        }
        dismiss()
    }
}

struct AcasaView: View {
    @State private var ai: AIMove?
    @State private var pushups = false
    @State private var picked: [String] = []
    @State private var training = false
    @State private var info: String?
    let groups = [("Piept si brate", "Flotari inclinate,Flotari declinate,Flotari diamant,Flotari late,Flotari pe genunchi,Cercuri cu bratele,Box in aer"),
                  ("Abdomen", "Plank,Plank lateral,Mountain climbers,Bicicleta,Russian twist,Forfecare,Hollow hold,Dead bug"),
                  ("Picioare si fesieri", "Ridicari pe varfuri,Wall sit,Step-up,Fandari laterale,Donkey kicks,Fire hydrant,Genuflexiuni bulgaresti"),
                  ("Spate", "Superman,Bird dog,Inot pe burta,Ingeri pe burta"),
                  ("Cardio", "Burpees,Alergare pe loc,Skaters,Sarituri din genuflexiune,Coarda imaginara"),
                  ("Mobilitate", "Stretching picioare,Pisica-vaca,Pozitia copilului,Rotiri de solduri")]
    var body: some View {
        NavigationStack {
            List {
                Section("🤖 AI numara repetarile") {
                    Button("Flotari") { pushups = true }
                    ForEach(AIMove.all) { m in
                        HStack {
                            Button(m.id) { ai = m }.buttonStyle(.borderless)
                            Spacer()
                            Button { info = m.id } label: { Image(systemName: "figure.arms.open") }.buttonStyle(.borderless)
                        }
                    }
                }
                ForEach(groups, id: \.0) { g in
                    Section("⏱ \(g.0)") {
                        ForEach(g.1.components(separatedBy: ","), id: \.self) { name in
                            Button {
                                if let i = picked.firstIndex(of: name) { picked.remove(at: i) } else { picked.append(name) }
                            } label: { Label(name, systemImage: picked.contains(name) ? "checkmark.circle.fill" : "circle") }
                            .swipeActions { Button("Muschi") { info = name }.tint(.red) }
                        }
                    }
                }
                NavigationLink("Programe gata facute") { SportView() }
            }
            .navigationTitle("Acasa")
            .safeAreaInset(edge: .bottom) {
                if !picked.isEmpty {
                    Button("▶️ Incepe (\(picked.count) exercitii)") { training = true }.buttonStyle(.borderedProminent).controlSize(.large).padding(6)
                }
            }
        }
        .sheet(isPresented: Binding(get: { info != nil }, set: { if !$0 { info = nil } })) { ExerciseInfo(name: info ?? "") }
        .fullScreenCover(item: $ai) { AICounterView(move: $0) }
        .fullScreenCover(isPresented: $training) { TimerView(moves: picked.map { Move(id: $0, icon: "figure.mixed.cardio", seconds: 40) }) }
        .fullScreenCover(isPresented: $pushups) {
            ContentView().overlay(alignment: .topTrailing) {
                Button { pushups = false } label: { Image(systemName: "xmark.circle.fill").font(.largeTitle) }.padding()
            }
        }
    }
}
