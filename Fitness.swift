import SwiftUI
import PhotosUI
import UserNotifications
import Vision
import Charts
import AVFoundation

struct Meal: Codable, Identifiable { var id = UUID(); var date = Date(); var name: String; var kcal: Int; var protein: Int; var tip: String }
struct Message: Codable, Identifiable { var id = UUID(); var mine: Bool; var text: String }

func dayKey(_ d: Date = Date()) -> String {
    let c = Calendar.current.dateComponents([.year, .month, .day], from: d)
    return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
}

struct AppData: Codable {
    var age = 25, height = 175, weight = 70, male = true, goal = 0, hour = 18
    var meals: [Meal] = []
    var chat: [Message] = []
    var water: [String: Int] = [:]
    var done: [String] = []
    var weights: [String: Int]?
}

@MainActor final class Store: ObservableObject {
    @Published var data = AppData() { didSet { UserDefaults.standard.set(try? JSONEncoder().encode(data), forKey: "fit") } }
    init() {
        if let d = UserDefaults.standard.data(forKey: "fit"), let v = try? JSONDecoder().decode(AppData.self, from: d) { data = v }
    }
    var today: [Meal] { data.meals.filter { dayKey($0.date) == dayKey() } }
    var eaten: Int { today.reduce(0) { $0 + $1.kcal } }
    var target: Int {
        let base = 10 * Double(data.weight) + 6.25 * Double(data.height) - 5 * Double(data.age) + (data.male ? 5 : -161)
        let change = data.age < 18 ? 0 : [0, -300, 250][data.goal]
        return max(Int(base * 1.45) + change, 1600)
    }
    var streak: Int {
        let push = UserDefaults.standard.dictionary(forKey: "days") ?? [:]
        let active = Set(data.done).union(push.keys)
        var d = Date(), n = 0
        if !active.contains(dayKey(d)) { d = Calendar.current.date(byAdding: .day, value: -1, to: d)! }
        while active.contains(dayKey(d)) { n += 1; d = Calendar.current.date(byAdding: .day, value: -1, to: d)! }
        return n
    }
    var profile: String {
        "Varsta \(data.age), \(data.height) cm, \(data.weight) kg, \(data.male ? "barbat" : "femeie"), obiectiv: \(["mentinere", "slabit usor", "masa musculara"][data.goal]). Azi: \(eaten)/\(target) kcal. Zile la rand: \(streak)."
    }

    var xp: Int {
        let push = (UserDefaults.standard.dictionary(forKey: "days") as? [String: Int]) ?? [:]
        return push.values.reduce(0, +) + data.done.count * 50 + data.meals.count * 10
    }

    func remind() {
        let center = UNUserNotificationCenter.current()
        let hour = data.hour
        center.requestAuthorization(options: [.alert, .sound]) { ok, _ in
            guard ok else { return }
            center.removeAllPendingNotificationRequests()
            let texts = ["Hai la antrenament! 10 minute conteaza.", "Flotarile te asteapta 💪", "Nu rupe seria! Misca-te azi.", "Zi de picioare: genuflexiuni!", "Bea apa si fa un antrenament scurt.", "Recordul tau poate cadea azi 🏆", "Si o plimbare e sport. Iesi putin!"]
            func add(_ id: String, _ text: String, _ c: DateComponents) {
                let content = UNMutableNotificationContent()
                content.title = "Antrenorul tau"
                content.body = text
                content.sound = .default
                center.add(UNNotificationRequest(identifier: id, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: c, repeats: true)))
            }
            for i in 0..<7 { add("sport\(i)", texts[i], DateComponents(hour: hour, weekday: i + 1)) }
            add("masa", "Fa o poza la pranz ca sa calculam caloriile 📸", DateComponents(hour: 13))
        }
    }
}

extension View {
    func card() -> some View { padding().frame(maxWidth: .infinity).background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22)) }
}

struct RootView: View {
    @StateObject private var store = Store()
    var body: some View {
        TabView {
            Dashboard().tabItem { Label("Azi", systemImage: "flame.fill") }
            AcasaView().tabItem { Label("Acasa", systemImage: "house.fill") }
            FoodView().tabItem { Label("Mancare", systemImage: "camera.fill") }
            CoachView().tabItem { Label("Antrenor", systemImage: "bubble.left.fill") }
            GymView().tabItem { Label("Sala", systemImage: "dumbbell.fill") }
        }
        .environmentObject(store)
        .tint(.orange)
        .preferredColorScheme(.dark)
        .onAppear { store.remind() }
    }
}

struct Ring: View {
    let value: Double; let color: Color
    @State private var shown = 0.0
    var body: some View {
        ZStack {
            Circle().stroke(color.opacity(0.2), lineWidth: 22)
            Circle().trim(from: 0, to: min(shown, 1)).stroke(color.gradient, style: StrokeStyle(lineWidth: 22, lineCap: .round)).rotationEffect(.degrees(-90))
        }
        .onAppear { withAnimation(.spring(duration: 1.2)) { shown = value } }
        .onChange(of: value) { _, v in withAnimation(.spring) { shown = v } }
    }
}

struct HomeView: View {
    @EnvironmentObject var s: Store
    @State private var settings = false
    var body: some View {
        let glasses = s.data.water[dayKey()] ?? 0
        let weights = (s.data.weights ?? [:]).sorted { $0.key < $1.key }
        let badges = [("🥉", s.xp >= 100), ("🥈", s.xp >= 500), ("🥇", s.xp >= 1500), ("🔥", s.streak >= 7), ("👑", s.streak >= 30)]
        let bmi = Double(s.data.weight) / pow(Double(s.data.height) / 100, 2)
        ScrollView {
            VStack(spacing: 16) {
                Button("⚙️ Profil") { settings = true }.sheet(isPresented: $settings) { ProfileView().environmentObject(s) }
                Text("Proteine azi: \(s.today.reduce(0) { $0 + $1.protein }) / \(s.data.weight * 14 / 10) g")
                VStack {
                    Text("🔥 \(s.streak) zile la rand").font(.title.bold())
                    Text("Nivel \(s.xp / 200 + 1) · \(s.xp) XP")
                    ProgressView(value: Double(s.xp % 200) / 200)
                    HStack { ForEach(badges, id: \.0) { b in Text(b.0).font(.largeTitle).opacity(b.1 ? 1 : 0.2) } }
                }.card()
                ZStack {
                    Ring(value: Double(s.eaten) / Double(s.target), color: .orange)
                    VStack {
                        Text("\(s.eaten)").font(.system(size: 50, weight: .heavy)).contentTransition(.numericText())
                        Text("din ~\(s.target) kcal")
                    }
                }.frame(width: 200, height: 200).padding()
                VStack {
                    Text("💧 \(glasses) / 8 pahare")
                    ProgressView(value: min(Double(glasses) / 8, 1)).tint(.cyan)
                    Button("+ Un pahar") { withAnimation { s.data.water[dayKey()] = glasses + 1 } }.buttonStyle(.borderedProminent).tint(.cyan)
                }.card()
                VStack {
                    Text("Greutate: \(s.data.weight) kg" + (s.data.age >= 18 ? String(format: " · IMC %.1f", bmi) : ""))
                    if weights.count > 1 {
                        Chart(weights, id: \.key) { LineMark(x: .value("Zi", String($0.key.suffix(5))), y: .value("kg", $0.value)) }
                            .chartYScale(domain: .automatic(includesZero: false)).frame(height: 140)
                    }
                    Button("Salveaza greutatea de azi") {
                        var w = s.data.weights ?? [:]
                        w[dayKey()] = s.data.weight
                        s.data.weights = w
                    }
                }.card()
            }.padding()
        }
        .background(LinearGradient(colors: [.orange.opacity(0.35), .black, .purple.opacity(0.3)], startPoint: .topLeading, endPoint: .bottomTrailing).ignoresSafeArea())
    }
}

struct Move: Identifiable { let id: String; let icon: String; let seconds: Int }

struct Program: Identifiable { let id: String; let moves: [Move] }

func make(_ list: [(String, String)], _ sec: Int) -> [Move] { list.map { Move(id: $0.0, icon: $0.1, seconds: $0.0 == "Pauza" ? 20 : sec) } }

struct SportView: View {
    @EnvironmentObject var s: Store
    @State private var camera = false
    @State private var program: Program?
    @State private var level = 40
    let jump = ("Jumping jacks", "figure.jumprope"), squat = ("Genuflexiuni", "figure.strengthtraining.functional"), rest = ("Pauza", "lungs.fill"), plank = ("Plank", "figure.core.training"), lunge = ("Fandari", "figure.walk"), run = ("Alergare pe loc", "figure.run"), stretch = ("Stretching", "figure.flexibility")
    var body: some View {
        let programs = [("Tot corpul", [jump, squat, rest, plank, lunge, run, stretch]),
                        ("Abdomen", [plank, ("Abdomene", "figure.core.training"), rest, ("Mountain climbers", "figure.run"), plank, stretch]),
                        ("Picioare", [squat, lunge, rest, ("Ridicari pe varfuri", "figure.stand"), squat, stretch]),
                        ("Cardio", [jump, run, rest, ("Genunchii sus", "figure.run"), jump, stretch])]
        ScrollView {
            VStack(spacing: 14) {
                Text("Antrenamente").font(.largeTitle.bold())
                if s.data.done.contains(dayKey()) { Text("✅ Gata pentru azi. Bravo!") }
                Picker("Nivel", selection: $level) { Text("Usor").tag(25); Text("Mediu").tag(40); Text("Greu").tag(55) }.pickerStyle(.segmented)
                ForEach(programs, id: \.0) { p in
                    Button { program = Program(id: p.0, moves: make(p.1, level)) } label: { Label(p.0, systemImage: p.1[0].1).font(.title3.bold()).card() }
                }
                Button { camera = true } label: { Label("Flotari cu camera AI", systemImage: "camera.viewfinder").font(.title3.bold()).card() }
            }.padding()
        }
        .fullScreenCover(item: $program) { TimerView(moves: $0.moves) }
        .fullScreenCover(isPresented: $camera) {
            ContentView().overlay(alignment: .topTrailing) {
                Button { camera = false } label: { Image(systemName: "xmark.circle.fill").font(.largeTitle) }.padding()
            }
        }
    }
}

struct TimerView: View {
    @EnvironmentObject var s: Store
    @Environment(\.dismiss) private var dismiss
    let moves: [Move]
    @State private var voice = AVSpeechSynthesizer()
    private func say(_ t: String) {
        let u = AVSpeechUtterance(string: t)
        u.voice = AVSpeechSynthesisVoice(language: "ro-RO")
        voice.speak(u)
    }
    @State private var i = 0
    @State private var left = 40
    @State private var pulse = false
    private let tick = Timer.publish(every: 1, on: .main, in: .common).autoconnect()
    var body: some View {
        let finished = i >= moves.count
        VStack(spacing: 30) {
            if finished {
                Text("🎉🏆🎉").font(.system(size: 80)).scaleEffect(pulse ? 1.2 : 0.8)
                Text("Antrenament terminat!").font(.title.bold())
            } else {
                Text(moves[i].id).font(.largeTitle.bold())
                Image(systemName: moves[i].icon).font(.system(size: 60)).foregroundStyle(.orange).scaleEffect(pulse ? 1.15 : 0.9)
                MuscleMap(on: musclesFor(moves[i].id)).scaleEffect(0.7).frame(height: 190)
                Text("\(left)").font(.system(size: 60, weight: .heavy)).contentTransition(.numericText())
            }
            Button(finished ? "Gata" : "Opreste") { dismiss() }.buttonStyle(.bordered)
        }
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            left = moves[0].seconds
            say(moves[0].id)
            withAnimation(.easeInOut(duration: 0.6).repeatForever()) { pulse = true }
        }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        .onReceive(tick) { _ in
            guard i < moves.count else { return }
            if left > 1 { withAnimation { left -= 1 } } else {
                i += 1
                if i < moves.count { left = moves[i].seconds; say(moves[i].id) } else { s.data.done.append(dayKey()); say("Bravo, ai terminat") }
            }
        }
    }
}

struct CameraPicker: UIViewControllerRepresentable {
    let done: (UIImage?) -> Void
    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let done: (UIImage?) -> Void
        init(_ d: @escaping (UIImage?) -> Void) { done = d }
        func imagePickerController(_ p: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) { done(info[.originalImage] as? UIImage) }
        func imagePickerControllerDidCancel(_ p: UIImagePickerController) { done(nil) }
    }
    func makeCoordinator() -> Coordinator { Coordinator(done) }
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let p = UIImagePickerController()
        p.sourceType = .camera
        p.delegate = context.coordinator
        return p
    }
    func updateUIViewController(_ p: UIImagePickerController, context: Context) {}
}

struct Food: Identifiable {
    let id: String; let name: String; let kcal: Int; let protein: Int
    // eticheta Vision, nume, kcal si proteine la 100 g (aproximativ)
    static let all: [Food] = "pizza,Pizza,266,11;hamburger,Burger,250,13;fries,Cartofi prajiti,312,3;salad,Salata,60,2;banana,Banana,89,1;apple,Mar,52,0;orange,Portocala,47,1;strawberry,Capsuni,32,1;grape,Struguri,69,1;bread,Paine,265,9;egg,Ou,155,13;rice,Orez fiert,130,3;pasta,Paste,158,6;soup,Supa / zeama,50,3;steak,Friptura,250,26;chicken,Piept de pui,165,31;fish,Peste,180,22;sausage,Carnati,300,13;cheese,Branza,300,20;yogurt,Iaurt,60,4;milk,Lapte,60,3;potato,Cartofi fierti,87,2;tomato,Rosii,18,1;cucumber,Castraveti,15,1;sandwich,Sandvis,250,11;cake,Tort,370,5;cookie,Biscuiti,480,6;chocolate,Ciocolata,540,7;ice_cream,Inghetata,207,4;pancake,Clatite,227,6;sushi,Sushi,145,6;nut,Nuci,620,15;sarmale,Sarmale,180,9;mamaliga,Mamaliga,85,2;placinta,Placinta,300,8;oats,Fulgi de ovaz,370,13".split(separator: ";").map {
        let p = $0.split(separator: ",").map(String.init)
        return Food(id: p[0], name: p[1], kcal: Int(p[2])!, protein: Int(p[3])!)
    }
}

struct FoodView: View {
    @EnvironmentObject var s: Store
    @State private var camera = false
    @State private var pick: PhotosPickerItem?
    @State private var found: [Food] = []
    @State private var grams = 200
    @State private var search = ""
    @State private var note = "Fa o poza, alege felul si cantitatea."
    var body: some View {
        NavigationStack {
            List {
                Button { camera = true } label: { Label("Fa o poza", systemImage: "camera.fill") }
                PhotosPicker(selection: $pick, matching: .images) { Label("Din galerie", systemImage: "photo") }
                Text(note).font(.footnote)
                Stepper("Cantitate: \(grams) g", value: $grams, in: 25...1000, step: 25)
                let options = search.isEmpty ? found : Food.all.filter { $0.name.localizedCaseInsensitiveContains(search) }
                ForEach(options) { f in
                    Button("+ \(f.name): \(f.kcal * grams / 100) kcal") {
                        s.data.meals.append(Meal(name: f.name, kcal: f.kcal * grams / 100, protein: f.protein * grams / 100, tip: "\(grams) g"))
                        found = []
                        search = ""
                    }
                }
                ForEach(s.data.meals.reversed()) { m in
                    VStack(alignment: .leading) {
                        Text("\(m.name): \(m.kcal) kcal, \(m.protein) g proteine").bold()
                        Text("\(dayKey(m.date)) · \(m.tip)").font(.caption)
                    }
                    .swipeActions { Button("Sterge", role: .destructive) { s.data.meals.removeAll { $0.id == m.id } } }
                }
            }
            .navigationTitle("Mancare")
            .searchable(text: $search, prompt: "Cauta manual un aliment")
            .fullScreenCover(isPresented: $camera) { CameraPicker { img in camera = false; if let img { analyze(img) } }.ignoresSafeArea() }
            .onChange(of: pick) { _, item in
                Task {
                    if let d = try? await item?.loadTransferable(type: Data.self), let img = UIImage(data: d) { analyze(img) }
                    pick = nil
                }
            }
        }
    }
    func analyze(_ img: UIImage) {
        let size = CGSize(width: 640, height: 640 * img.size.height / img.size.width)
        let small = UIGraphicsImageRenderer(size: size).image { _ in img.draw(in: CGRect(origin: .zero, size: size)) }
        guard let cg = small.cgImage else { return }
        let request = VNClassifyImageRequest()
        try? VNImageRequestHandler(cgImage: cg).perform([request])
        var list: [Food] = []
        for label in (request.results ?? []) where label.confidence > 0.1 {
            for f in Food.all where "_\(label.identifier)_".contains("_\(f.id)_") && !list.contains(where: { $0.id == f.id }) { list.append(f) }
        }
        found = Array(list.prefix(5))
        note = found.isEmpty ? "Nu am recunoscut. Cauta manual sus." : "Ce ai in poza? Alege:"
    }
}

enum Brain {
    static func answer(_ q: String, _ s: AppData, target: Int, eaten: Int) -> String {
        let t = q.lowercased().folding(options: .diacriticInsensitive, locale: nil)
        let topics: [([String], String)] = [
            (["durere", "doare", "ameteal", "accident"], "Opreste exercitiul. Daca durerea e puternica, persista sau ai ameteli, mergi la medic."),
            (["protein"], "Tinteste cam \(s.weight * 14 / 10) g proteine pe zi: oua, pui, peste, iaurt, fasole, branza."),
            (["calor", "cat sa manc"], "Tinta ta e ~\(target) kcal. Azi ai \(eaten), deci mai ramân \(max(target - eaten, 0))."),
            (["slab", "burta", "grasime"], "Mergi pe ritm lent: mese regulate, legume si proteine, miscare zilnica si somn. Nu sari mese. Grasimea nu scade doar de pe burta."),
            (["masa", "muschi"], "Antreneaza fortă de 3 ori pe saptamana, creste treptat repetarile, mananca destul si dormi 8 ore."),
            (["mananc", "reteta", "mic dejun", "cina"], "Idei: ovaz cu iaurt si banana; orez cu pui si salata; omleta cu legume; zeama si paine integrala."),
            (["flotar"], "Corp drept, coate la ~45 de grade, piept aproape de podea. Fa 3 serii, cu 1-2 repetari ramase in rezerva."),
            (["somn", "dorm", "obosit"], "Somnul e antrenament: 7-9 ore. Daca esti rupt, fa azi doar plimbare si stretching."),
            (["apa"], "Bea apa pe parcursul zilei, mai mult la efort. Urina galben deschis e semn bun."),
            (["motiv", "lene", "n-am chef", "nu am chef"], "Fa doar 2 minute. De obicei continui. Constanta bate intensitatea."),
            (["incalz"], "5 minute: mers alert, rotiri de brate si solduri, 10 genuflexiuni usoare."),
            (["plan", "antrenament", "sport"], "Luni tot corpul, marti cardio, miercuri odihna activa, joi picioare, vineri abdomen, sambata flotari, duminica plimbare.")]
        return topics.first { $0.0.contains { t.contains($0) } }?.1 ?? "Pot raspunde despre: proteine, calorii, slabit, masa musculara, mancare, flotari, somn, apa, motivatie, incalzire si plan."
    }
}

struct CoachView: View {
    @EnvironmentObject var s: Store
    @State private var text = ""
    var body: some View {
        VStack {
            ScrollView {
                VStack(spacing: 8) {
                    Text("Antrenorul tau").font(.title2.bold())
                    ForEach(s.data.chat) { m in
                        Text(m.text).padding(12)
                            .background(m.mine ? Color.orange.opacity(0.8) : Color.gray.opacity(0.3), in: RoundedRectangle(cornerRadius: 16))
                            .frame(maxWidth: .infinity, alignment: m.mine ? .trailing : .leading)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }.padding()
            }
            .defaultScrollAnchor(.bottom)
            ScrollView(.horizontal) {
                HStack { ForEach(["Plan", "Ce mananc?", "Proteine", "Motivatie"], id: \.self) { q in Button(q) { send(q) }.buttonStyle(.bordered) } }.padding(.horizontal)
            }
            HStack {
                TextField("Scrie...", text: $text).textFieldStyle(.roundedBorder)
                Button { send(text); text = "" } label: { Image(systemName: "arrow.up.circle.fill").font(.title) }.disabled(text.isEmpty)
            }.padding()
        }
    }
    func send(_ q: String) {
        let a = Brain.answer(q, s.data, target: s.target, eaten: s.eaten)
        withAnimation { s.data.chat += [Message(mine: true, text: q), Message(mine: false, text: a)] }
    }
}

struct ProfileView: View {
    @EnvironmentObject var s: Store
    var body: some View {
        NavigationStack {
            Form {
                Section("Despre tine") {
                    Stepper("Varsta: \(s.data.age)", value: $s.data.age, in: 12...90)
                    Stepper("Inaltime: \(s.data.height) cm", value: $s.data.height, in: 120...220)
                    Stepper("Greutate: \(s.data.weight) kg", value: $s.data.weight, in: 35...200)
                    Toggle("Barbat", isOn: $s.data.male)
                    Picker("Obiectiv", selection: $s.data.goal) {
                        Text("Mentinere").tag(0); Text("Slabit usor").tag(1); Text("Masa musculara").tag(2)
                    }
                }
                Section("Memento zilnic") {
                    Stepper("Sport la ora \(s.data.hour):00", value: $s.data.hour, in: 7...22)
                }
            }
            .navigationTitle("Profil")
            .onChange(of: s.data.hour) { _, _ in s.remind() }
        }
    }
}
