import SwiftUI

// p piept, u umeri, b biceps, t triceps, a abdomen, q coapse fata, f fesieri, h femurali, g gambe, s spate, l lombar
let muscleNames = ["p": "Piept", "u": "Umeri", "b": "Biceps", "t": "Triceps", "a": "Abdomen", "q": "Cvadriceps", "f": "Fesieri", "h": "Femurali", "g": "Gambe", "s": "Spate", "l": "Lombari"]

let muscleTable: [(String, String)] = [
    ("presa umeri", "u t"), ("ridicari laterale", "u"), ("biceps", "b"), ("triceps", "t"), ("dips", "t p u"),
    ("impins", "p t u"), ("flotari diamant", "t p"), ("flotari", "p t u a"), ("ramat", "s b"), ("tractiuni", "s b"),
    ("indreptari", "h f l"), ("bulgaresti", "q f"), ("genuflexiuni", "q f h"), ("fandari", "q f h"), ("pod", "f h"),
    ("ridicari de picioare", "a"), ("varfuri", "g"), ("genunchii", "q a g"), ("jumping", "u g q"), ("plank", "a u l"),
    ("abdomen", "a"), ("russian", "a"), ("forfecare", "a"), ("bicicleta", "a q"), ("hollow", "a"), ("dead bug", "a"),
    ("climbers", "a u q"), ("wall sit", "q f"), ("step", "q f"), ("donkey", "f"), ("hydrant", "f"), ("superman", "l f s"),
    ("bird", "l f a"), ("inot", "s l"), ("ingeri", "s u"), ("burpees", "q p a u"), ("alergare", "q g"), ("skaters", "f q g"),
    ("sarituri", "q f g"), ("coarda", "g u"), ("cercuri", "u"), ("box", "u t a"), ("stretching", "h q"), ("pisica", "l a"),
    ("pozitia", "l s"), ("solduri", "f l")]

func musclesFor(_ name: String) -> [String] {
    let n = name.lowercased()
    return muscleTable.first { n.contains($0.0) }?.1.components(separatedBy: " ") ?? []
}

let guides: [String: String] = [
    "Genuflexiuni": "Corect: sold in spate, coapse aproape paralele, piept sus.\nGreseli: calcaie ridicate, genunchi spre interior, spate rotunjit.",
    "Fandari": "Corect: pas mare, trunchi drept, coboara vertical.\nGreseli: aplecare in fata, genunchi spre interior.",
    "Flexii biceps": "Corect: cot lipit de corp, miscare lenta.\nGreseli: balans din spate, coate care fug in fata.",
    "Presa umeri": "Corect: abdomen incordat, impinge ambele brate egal.\nGreseli: arcuirea spatelui.",
    "Ridicari laterale": "Corect: brate aproape intinse, pana la umeri.\nGreseli: avant, ridicare peste umeri.",
    "Ridicari de picioare": "Corect: spate lipit de podea, picioare intinse.\nGreseli: lombari desprinsi, genunchi indoiti mult."]

struct MuscleMap: View {
    let on: [String]
    @State private var pulse = false
    var body: some View {
        VStack {
            HStack(spacing: 20) { figure(back: false); figure(back: true) }
            Text(on.compactMap { muscleNames[$0] }.joined(separator: " · ")).font(.headline)
        }
        .onAppear { withAnimation(.easeInOut(duration: 0.8).repeatForever()) { pulse = true } }
    }
    func part(_ m: String, _ w: CGFloat, _ h: CGFloat, _ x: CGFloat, _ y: CGFloat) -> some View {
        let active = on.contains(m)
        return Capsule().fill(active ? Color.red : Color.gray.opacity(0.4)).frame(width: w, height: h)
            .shadow(color: active ? .red : .clear, radius: pulse ? 9 : 2).position(x: x, y: y)
    }
    func figure(back: Bool) -> some View {
        VStack(spacing: 2) {
            ZStack {
                Circle().fill(.gray).frame(width: 24).position(x: 60, y: 13)
                part("u", 20, 20, 33, 38); part("u", 20, 20, 87, 38)
                part(back ? "t" : "b", 13, 40, 24, 66); part(back ? "t" : "b", 13, 40, 96, 66)
                if back {
                    part("s", 40, 38, 60, 48); part("l", 24, 24, 60, 80); part("f", 40, 24, 60, 103)
                } else {
                    part("p", 40, 24, 60, 43); part("a", 26, 46, 60, 81)
                }
                part(back ? "h" : "q", 19, 58, 49, 142); part(back ? "h" : "q", 19, 58, 71, 142)
                part("g", 14, 46, 49, 196); part("g", 14, 46, 71, 196)
            }.frame(width: 120, height: 222)
            Text(back ? "Spate" : "Fata").font(.caption)
        }
    }
}

struct ExerciseInfo: View {
    let name: String
    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Text(name).font(.title.bold())
                MuscleMap(on: musclesFor(name))
                Text(guides[name] ?? "Miscare controlata, fara avant. Opreste-te daca apare durere.").padding()
            }.padding()
        }.presentationDetents([.large])
    }
}
