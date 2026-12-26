import SwiftUI
import Charts
import UserNotifications

struct Ex: Codable, Identifiable, Hashable { var id = UUID(); var name: String; var muscle: String; var note = ""; var inc = 2.5; var avoid = false }
struct Routine: Codable, Identifiable { var id = UUID(); var name: String; var ex: [UUID] = [] }
struct SetLog: Codable, Identifiable { var id = UUID(); var date = Date(); var ex: UUID; var kg: Double; var reps: Int; var rir: Int; var kind: String
    var e1rm: Double { let r = reps + rir; return r <= 1 ? kg : kg * (1 + Double(r) / 30) } }

let muscles = ["Piept", "Spate", "Umeri", "Brate", "Abdomen", "Picioare"]

struct GymData: Codable {
    var ex: [Ex] = [("Impins la piept", 0), ("Ramat cu bara", 1), ("Tractiuni la helcometru", 1), ("Presa umeri", 2), ("Flexii biceps", 3), ("Extensii triceps", 3), ("Abdomene la cablu", 4), ("Genuflexiuni cu bara", 5), ("Indreptari romanesti", 5)].map { Ex(name: $0.0, muscle: muscles[$0.1]) }
    var routines: [Routine] = []
    var sets: [SetLog] = []
}

final class GymStore: ObservableObject {
    @Published var d = GymData() { didSet { UserDefaults.standard.set(try? JSONEncoder().encode(d), forKey: "gym") } }
    init() { if let x = UserDefaults.standard.data(forKey: "gym"), let v = try? JSONDecoder().decode(GymData.self, from: x) { d = v } }
    func work(_ id: UUID) -> [SetLog] { d.sets.filter { $0.ex == id && $0.kind != "Incalzire" } }
    func previous(_ id: UUID) -> [SetLog] {
        let old = work(id).filter { !Calendar.current.isDateInToday($0.date) }
        guard let last = old.last else { return [] }
        return old.filter { Calendar.current.isDate($0.date, inSameDayAs: last.date) }
    }
    func best(_ id: UUID) -> [(day: String, value: Double)] {
        Dictionary(grouping: work(id)) { dayKey($0.date) }.map { (day: $0.key, value: $0.value.map(\.e1rm).max() ?? 0) }.sorted { $0.day < $1.day }
    }
    // progresie dubla: intai repetari (8-12), apoi greutate
    func target(_ e: Ex) -> (kg: Double, reps: Int, text: String) {
        let p = previous(e.id)
        guard let top = p.map(\.kg).max() else { return (20, 8, "Prima data: alege o greutate cu 2-3 repetari in rezerva") }
        let s = p.filter { $0.kg == top }
        let low = s.map(\.reps).min() ?? 8
        if low >= 12 { return (top + e.inc, 8, "Creste greutatea cu \(e.inc.formatted()) kg") }
        if low < 8 && s.contains(where: { $0.rir == 0 }) { return ((top * 0.95 / e.inc).rounded(.down) * e.inc, 8, "Prea greu data trecuta: scade putin") }
        return (top, max(low + 1, 8), "Aceeasi greutate, inca o repetare")
    }
    func plateau(_ id: UUID) -> Bool {
        let h = best(id).map(\.value)
        return h.count >= 4 && h.suffix(3).max()! <= h.dropLast(3).max()!
    }
    // serii efective: fara incalzire, max 4 repetari in rezerva, ultimele 7 zile
    func volume(_ muscle: String) -> Int {
        let ids = Set(d.ex.filter { $0.muscle == muscle }.map(\.id))
        return d.sets.filter { ids.contains($0.ex) && $0.kind != "Incalzire" && $0.rir <= 4 && $0.date > Date().addingTimeInterval(-7 * 86400) }.count
    }
    var csv: URL {
        let rows = d.sets.map { s in "\(dayKey(s.date)),\(d.ex.first { $0.id == s.ex }?.name ?? "?"),\(s.kg),\(s.reps),\(s.rir),\(s.kind)" }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("antrenamente.csv")
        try? (["data,exercitiu,kg,repetari,rir,tip"] + rows).joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
        return url
    }
}

struct Heatmap: View {
    @ObservedObject var g: GymStore
    @State private var glow = false
    func color(_ m: String) -> Color {
        let v = g.volume(m)
        return v == 0 ? .gray.opacity(0.35) : v < 10 ? .yellow : v <= 20 ? .green : .red
    }
    func part(_ m: String, _ w: CGFloat, _ h: CGFloat, _ x: CGFloat, _ y: CGFloat) -> some View {
        Capsule().fill(color(m).gradient).frame(width: w, height: h).shadow(color: color(m), radius: glow ? 8 : 1).position(x: x, y: y)
    }
    var body: some View {
        VStack {
            ZStack {
                Circle().fill(.gray).frame(width: 36).position(x: 100, y: 22)
                part("Umeri", 28, 28, 62, 60); part("Umeri", 28, 28, 138, 60)
                part("Piept", 56, 34, 100, 68)
                part("Spate", 12, 56, 70, 100); part("Spate", 12, 56, 130, 100)
                part("Abdomen", 38, 56, 100, 116)
                part("Brate", 18, 82, 46, 110); part("Brate", 18, 82, 154, 110)
                part("Picioare", 28, 112, 83, 205); part("Picioare", 28, 112, 117, 205)
            }.frame(width: 200, height: 265)
            ForEach(muscles, id: \.self) { m in Text("\(m): \(g.volume(m)) serii / 7 zile").font(.caption).foregroundStyle(color(m)) }
            Text("Galben: sub 10 · Verde: 10-20 · Rosu: peste 20").font(.caption2)
        }
        .onAppear { withAnimation(.easeInOut(duration: 1.2).repeatForever()) { glow = true } }
    }
}

struct GymView: View {
    @StateObject private var g = GymStore()
    @State private var name = ""
    @State private var muscle = "Piept"
    @State private var routine = ""
    var body: some View {
        NavigationStack {
            List {
                Section("Rutine") {
                    ForEach($g.d.routines) { $r in NavigationLink(r.name) { RoutineView(g: g, r: $r) } }
                        .onDelete { g.d.routines.remove(atOffsets: $0) }
                    HStack {
                        TextField("Rutina noua", text: $routine)
                        Button("Adauga") { g.d.routines.append(Routine(name: routine)); routine = "" }.disabled(routine.isEmpty)
                    }
                }
                Section("Exercitii") {
                    ForEach(g.d.ex) { e in NavigationLink { LogView(g: g, id: e.id) } label: { Text((e.avoid ? "⚠️ " : "") + e.name) } }
                    TextField("Exercitiu nou", text: $name)
                    Picker("Grupa", selection: $muscle) { ForEach(muscles, id: \.self) { Text($0) } }
                    Button("Adauga exercitiu") { g.d.ex.append(Ex(name: name, muscle: muscle)); name = "" }.disabled(name.isEmpty)
                }
                Section("Harta musculara") { Heatmap(g: g).frame(maxWidth: .infinity) }
                ShareLink("Exporta CSV", item: g.csv)
            }
            .navigationTitle("Sala")
        }
    }
}

struct RoutineView: View {
    @ObservedObject var g: GymStore
    @Binding var r: Routine
    var body: some View {
        List {
            ForEach(r.ex, id: \.self) { id in
                if let e = g.d.ex.first(where: { $0.id == id }) { NavigationLink(e.name) { LogView(g: g, id: id) } }
            }
            .onDelete { r.ex.remove(atOffsets: $0) }
            .onMove { r.ex.move(fromOffsets: $0, toOffset: $1) }
            Menu("Adauga exercitiu") { ForEach(g.d.ex.filter { !$0.avoid }) { e in Button(e.name) { r.ex.append(e.id) } } }
        }
        .navigationTitle(r.name)
        .toolbar { EditButton() }
    }
}

struct LogView: View {
    @ObservedObject var g: GymStore
    let id: UUID
    @State private var kg = 20.0
    @State private var reps = 8
    @State private var rir = 2
    @State private var kind = "Normala"
    @State private var rest = 120
    @State private var end: Date?
    @State private var record = false
    var body: some View {
        if let i = g.d.ex.firstIndex(where: { $0.id == id }) {
            let e = g.d.ex[i]
            let t = g.target(e)
            List {
                Section("Muschi lucrati") { MuscleMap(on: musclesFor(e.name)).frame(maxWidth: .infinity) }
                Section("Tinta de azi") {
                    Text("\(t.kg.formatted()) kg x \(t.reps) · \(t.text)").bold()
                    Text("Data trecuta: " + g.previous(id).map { "\($0.kg.formatted())x\($0.reps)" }.joined(separator: ", ")).foregroundStyle(.secondary)
                    if g.plateau(id) { Text("📉 Platou 3 sesiuni: incearca o saptamana cu -10% sau schimba exercitiul.") }
                }
                Section("Serie noua") {
                    HStack { Text("Kg"); TextField("Kg", value: $kg, format: .number).keyboardType(.decimalPad).multilineTextAlignment(.trailing) }
                    Stepper("Pas \(e.inc.formatted()) kg", value: $kg, in: 0...500, step: e.inc)
                    Stepper("Repetari: \(reps)", value: $reps, in: 1...50)
                    Stepper("In rezerva (RIR): \(rir)", value: $rir, in: 0...5)
                    Picker("Tip", selection: $kind) { ForEach(["Incalzire", "Normala", "Drop", "Esec", "Superset"], id: \.self) { Text($0) } }
                    Button("✅ Salveaza seria") { save() }.font(.title2.bold())
                    if record { Text("🏆 Record nou!").font(.title).transition(.scale) }
                }
                Section("Pauza") {
                    Stepper("\(rest) secunde", value: $rest, in: 30...300, step: 15)
                    if let end { Text(timerInterval: Date()...max(end, Date()), countsDown: true).font(.system(size: 50, weight: .heavy)) }
                }
                Section("Calculator discuri (bara 20 kg), pe fiecare parte") { Text(plates(kg)) }
                Section("Incalzire") {
                    ForEach([(0.4, 8), (0.6, 5), (0.8, 3)], id: \.1) { w in Text("\(((kg * w.0 / 2.5).rounded() * 2.5).formatted()) kg x \(w.1)") }
                }
                Section("Progres 1RM estimat") {
                    Chart(g.best(id), id: \.day) { LineMark(x: .value("Zi", String($0.day.suffix(5))), y: .value("kg", $0.value)); PointMark(x: .value("Zi", String($0.day.suffix(5))), y: .value("kg", $0.value)) }.frame(height: 150)
                }
                Section("Seriile de azi (gliseaza ca sa stergi)") {
                    let today = g.d.sets.filter { $0.ex == id && Calendar.current.isDateInToday($0.date) }
                    ForEach(today) { s in Text("\(s.kg.formatted()) kg x \(s.reps) · RIR \(s.rir) · \(s.kind)") }
                        .onDelete { o in let ids = o.map { today[$0].id }; g.d.sets.removeAll { ids.contains($0.id) } }
                }
                Section("Note si reglaje") {
                    TextField("Ex: banca la treapta 3", text: $g.d.ex[i].note, axis: .vertical)
                    Picker("Pas greutate", selection: $g.d.ex[i].inc) { ForEach([1.0, 1.25, 2.5, 5.0], id: \.self) { Text($0.formatted()) } }
                    Toggle("Evita (accidentare)", isOn: $g.d.ex[i].avoid)
                }
            }
            .navigationTitle(e.name)
            .onAppear { kg = t.kg; reps = t.reps }
        }
    }
    func plates(_ total: Double) -> String {
        var left = max(total - 20, 0) / 2
        var out: [String] = []
        for p in [25.0, 20, 15, 10, 5, 2.5, 1.25] { while left >= p { left -= p; out.append(p.formatted()) } }
        return (out.isEmpty ? "doar bara" : out.joined(separator: " + ")) + (left > 0.01 && total > 20 ? " (rest \(left.formatted()) kg)" : "")
    }
    func save() {
        let set = SetLog(ex: id, kg: kg, reps: reps, rir: rir, kind: kind)
        let old = g.work(id).map(\.e1rm).max()
        withAnimation(.bouncy) { record = kind != "Incalzire" && old != nil && set.e1rm > old! + 0.01 }
        g.d.sets.append(set)
        end = Date().addingTimeInterval(Double(rest))
        let c = UNMutableNotificationContent()
        c.title = "Pauza gata"
        c.body = "Urmatoarea serie!"
        c.sound = .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "rest", content: c, trigger: UNTimeIntervalNotificationTrigger(timeInterval: Double(rest), repeats: false)))
    }
}
