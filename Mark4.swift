import SwiftUI
import PhotosUI

struct Check: Codable { var sleep = 3.0, fatigue = 3.0, stress = 3.0, pain = 0.0, waist = 0.0
    var score: Int { min(100, max(0, Int((sleep + 6 - fatigue + 6 - stress - 3) / 12 * 100 - pain * 5))) } }

func loadChecks() -> [String: Check] {
    guard let d = UserDefaults.standard.data(forKey: "checks") else { return [:] }
    return (try? JSONDecoder().decode([String: Check].self, from: d)) ?? [:]
}

// omulet desenat care face flotari
struct PushupMan: View {
    var body: some View {
        TimelineView(.animation) { time in
            Canvas { c, size in
                let t = (sin(time.date.timeIntervalSinceReferenceDate * 2.5) + 1) / 2
                let w = size.width, h = size.height
                let feet = CGPoint(x: w * 0.82, y: h * 0.86)
                let hand = CGPoint(x: w * 0.3, y: h * 0.86)
                let shoulder = CGPoint(x: w * 0.3, y: h * (0.38 + 0.3 * t))
                let elbow = CGPoint(x: w * (0.3 + 0.12 * t), y: (shoulder.y + hand.y) / 2)
                var body = Path()
                body.move(to: feet); body.addLine(to: shoulder); body.addLine(to: elbow); body.addLine(to: hand)
                c.stroke(body, with: .color(.orange), style: StrokeStyle(lineWidth: 12, lineCap: .round, lineJoin: .round))
                c.fill(Path(ellipseIn: CGRect(x: shoulder.x - 38, y: shoulder.y - 26, width: 30, height: 30)), with: .color(.orange))
                c.fill(Path(CGRect(x: w * 0.1, y: h * 0.9, width: w * 0.8, height: 3)), with: .color(.gray))
            }
        }
        .frame(height: 130)
    }
}

struct Splash: View {
    @State private var go = false
    @State private var show = true
    var body: some View {
        ZStack {
            RootView()
            if show {
                Color.black.ignoresSafeArea()
                VStack(spacing: 20) {
                    Image(systemName: "dumbbell.fill").font(.system(size: 90)).foregroundStyle(.orange.gradient)
                        .rotationEffect(.degrees(go ? 0 : -180)).scaleEffect(go ? 1 : 0.2).offset(y: go ? -20 : 40)
                    Text("FitCoach Mark 5").font(.largeTitle.bold()).foregroundStyle(.white).opacity(go ? 1 : 0)
                }
                .transition(.opacity)
            }
        }
        .task {
            withAnimation(.spring(duration: 0.9, bounce: 0.5)) { go = true }
            try? await Task.sleep(for: .seconds(1.6))
            withAnimation { show = false }
        }
    }
}

struct Dashboard: View {
    @EnvironmentObject var s: Store
    @State private var checks = loadChecks()
    @State private var checkin = false
    @State private var sets = 0
    var week: [String] { (0..<7).map { dayKey(Date().addingTimeInterval(Double(-$0) * 86400)) } }
    var body: some View {
        let today = checks[dayKey()]
        let push = (UserDefaults.standard.dictionary(forKey: "days") as? [String: Int]) ?? [:]
        let pushups = week.reduce(0) { $0 + (push[$1] ?? 0) }
        let workouts = week.filter { s.data.done.contains($0) }.count
        let protein = s.today.reduce(0) { $0 + $1.protein }
        let report = "Raport FitCoach (7 zile): \(sets) serii la sala, \(pushups) flotari, \(workouts) zile cu circuit, serie de \(s.streak) zile."
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    PushupMan().card()
                    TodayPlan(check: today).card()
                    ZStack {
                        Ring(value: Double(s.eaten) / Double(s.target), color: .orange).frame(width: 220, height: 220)
                        Ring(value: Double(protein) / Double(s.data.weight * 14 / 10), color: .pink).frame(width: 170, height: 170)
                        Ring(value: Double(s.data.water[dayKey()] ?? 0) / 8, color: .cyan).frame(width: 120, height: 120)
                        Text("🔥\(s.streak)").font(.title.bold())
                    }.padding()
                    Text("\(s.eaten)/\(s.target) kcal · \(protein) g proteine").font(.headline)
                    Button("💧 + pahar de apa") { s.data.water[dayKey(), default: 0] += 1 }.buttonStyle(.borderedProminent).tint(.cyan)
                    VStack(spacing: 8) {
                        if let today {
                            Text("Pregatire: \(today.score)/100").font(.title2.bold())
                            ProgressView(value: Double(today.score) / 100).tint(today.score > 65 ? .green : .orange)
                            Text(today.pain >= 4 ? "Ai durere: nu forta zona si, daca persista, mergi la medic." : today.score > 65 ? "Zi buna pentru antrenament greu." : "Fa mai usor azi: cu 10% mai putina greutate.")
                        }
                        Button("📝 Check-in zilnic") { checkin = true }.buttonStyle(.bordered)
                    }.card()
                    VStack(spacing: 8) {
                        Text("Provocarea saptamanii: 100 flotari").bold()
                        ProgressView(value: min(Double(pushups) / 100, 1)).tint(.purple)
                        Text(pushups >= 100 ? "🏆 Castigata!" : "\(pushups)/100")
                        Text(report).font(.footnote)
                        ShareLink("Trimite raportul antrenorului", item: report)
                    }.card()
                    NavigationLink("📸 Poze de progres") { PhotosView() }.card()
                    NavigationLink("📊 Niveluri, greutate si profil") { HomeView() }.card()
                }.padding()
            }
            .background(LinearGradient(colors: [.indigo.opacity(0.5), .black, .orange.opacity(0.3)], startPoint: .top, endPoint: .bottom).ignoresSafeArea())
            .navigationTitle("FitCoach")
        }
        .sheet(isPresented: $checkin) {
            CheckinView(check: today ?? Check()) { c in
                checks[dayKey()] = c
                UserDefaults.standard.set(try? JSONEncoder().encode(checks), forKey: "checks")
                checkin = false
            }
        }
        .onAppear { sets = GymStore().d.sets.filter { week.contains(dayKey($0.date)) && $0.kind != "Incalzire" }.count }
    }
}

struct CheckinView: View {
    @State var check: Check
    let save: (Check) -> Void
    func row(_ title: String, _ v: Binding<Double>, _ range: ClosedRange<Double>) -> some View {
        VStack(alignment: .leading) {
            Text("\(title): \(Int(v.wrappedValue))")
            Slider(value: v, in: range, step: 1)
        }
    }
    var body: some View {
        Form {
            row("Calitatea somnului (1-5)", $check.sleep, 1...5)
            row("Oboseala (1-5)", $check.fatigue, 1...5)
            row("Stres (1-5)", $check.stress, 1...5)
            row("Durere articulara (0-10)", $check.pain, 0...10)
            HStack { Text("Talie (cm)"); TextField("0", value: $check.waist, format: .number).keyboardType(.decimalPad).multilineTextAlignment(.trailing) }
            Button("Salveaza") { save(check) }.font(.title3.bold())
        }
    }
}

struct PhotosView: View {
    @State private var pick: PhotosPickerItem?
    @State private var files: [URL] = []
    private let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    var body: some View {
        ScrollView {
            PhotosPicker("Adauga poza de azi", selection: $pick, matching: .images).buttonStyle(.borderedProminent)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())]) {
                ForEach(files, id: \.self) { url in
                    if let img = UIImage(contentsOfFile: url.path) {
                        VStack {
                            Image(uiImage: img).resizable().scaledToFit()
                            Text(url.lastPathComponent.prefix(10)).font(.caption)
                        }
                        .contextMenu { Button("Sterge", role: .destructive) { try? FileManager.default.removeItem(at: url); reload() } }
                    }
                }
            }.padding()
        }
        .navigationTitle("Progres")
        .onAppear { reload() }
        .onChange(of: pick) { _, item in
            Task {
                if let d = try? await item?.loadTransferable(type: Data.self) {
                    try? d.write(to: folder.appendingPathComponent("\(dayKey())-\(Int(Date().timeIntervalSince1970)).jpg"))
                    reload()
                }
                pick = nil
            }
        }
    }
    func reload() {
        files = ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []).filter { $0.pathExtension == "jpg" }.sorted { $0.lastPathComponent > $1.lastPathComponent }
    }
}

struct TodayPlan: View {
    let check: Check?
    @State private var run = false
    var plan: (title: String, moves: [Move]) {
        let plans = [("Tot corpul", "Jumping jacks,Genuflexiuni,Flotari,Plank,Fandari"),
                     ("Abdomen", "Plank,Abdomene,Bicicleta,Dead bug,Plank lateral"),
                     ("Picioare", "Genuflexiuni,Fandari,Pod fesier,Wall sit,Ridicari pe varfuri"),
                     ("Cardio", "Jumping jacks,Alergare pe loc,Skaters,Mountain climbers,Genunchii sus"),
                     ("Spate si postura", "Superman,Bird dog,Ingeri pe burta,Pod fesier,Pisica-vaca")]
        var p = plans[Calendar.current.component(.weekday, from: Date()) % plans.count]
        var seconds = 40
        if let check, check.pain >= 4 {
            p = ("Recuperare usoara", "Pisica-vaca,Pozitia copilului,Stretching picioare,Rotiri de solduri")
            seconds = 30
        } else if let check, check.score < 50 {
            seconds = 25
        }
        var moves: [Move] = []
        for name in p.1.components(separatedBy: ",") {
            if !moves.isEmpty { moves.append(Move(id: "Pauza", icon: "lungs.fill", seconds: 20)) }
            moves.append(Move(id: name, icon: "figure.mixed.cardio", seconds: seconds))
        }
        return (p.0, moves)
    }
    var body: some View {
        let today = plan
        VStack(spacing: 8) {
            Text("Planul de azi: \(today.title)").font(.title3.bold())
            MuscleMap(on: Array(Set(today.moves.flatMap { musclesFor($0.id) })).sorted()).scaleEffect(0.6).frame(height: 190)
            Button("▶️ Porneste") { run = true }.buttonStyle(.borderedProminent).controlSize(.large)
        }
        .fullScreenCover(isPresented: $run) { TimerView(moves: today.moves) }
    }
}
