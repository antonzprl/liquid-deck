// Add-ons: buttons of your own in the data folder (addons/NAME/addon.json), which stay with every version of the app, and the ones that come with it (engine/addons).
// This file reads what they are called, the engine runs them (engine/src/addons.js).
import SwiftUI

struct AddOn: Decodable {
    struct Button: Decodable { let id, name: String; var icon, detail, press, hold, words, about, face: String? }
    /// something it needs from you first: name and note stand under Connections, needs and do on the button, missing if Claude Code is not there
    struct Lever: Decodable { let name: String; var note, needs, missing, `do`: String? }
    /// something to choose, shown with its button. What is chosen comes back in State.options
    struct Option: Decodable { let id, name: String; var note: String? }
    let id, name: String, api: Int, buttons: [Button]
    var options: [Option]?
    var `switch`: Lever?

    static let api = 1              // the same number as in addons.js
    /// your own first: one with the same id takes the place of ours, in addons.js too
    static let own = load(BASE + "/addons")
    static let builtIn = load((ENV["NEO_ENGINE"] ?? Bundle.main.resourcePath! + "/engine") + "/addons").filter { a in !own.contains { $0.id == a.id } }
    static let all = own + builtIn
    private static func load(_ dir: String) -> [AddOn] {
        let names = ((try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? []).sorted()
        var seen = Set<String>()
        return names.compactMap { Safe.read("\(dir)/\($0)/addon.json", AddOn.self) }.filter { $0.api <= api && seen.insert($0.id).inserted }
    }
    var kinds: [Kind] {
        buttons.map { Kind(id: $0.id, name: $0.name, icon: $0.icon ?? "puzzlepiece.extension.fill", detail: $0.detail ?? "From \(name)", engine: "addon:\(id):\($0.id)", press: $0.press, hold: $0.hold) }
    }
    static func of(_ kind: String) -> (add: AddOn, button: Button)? { all.lazy.compactMap { a in a.buttons.first { $0.id == kind }.map { (a, $0) } }.first }
    /// it draws the whole key itself, so another icon would change nothing
    static func ownFace(_ kind: Kind) -> Bool { kind.engine.hasPrefix("addon:") && of(kind.id)?.button.face == "own" }

    /// what the engine says about one that runs
    struct State: Equatable {
        var on = false, found = true, rows: [[String]] = [], options: [String: Bool] = [:]
        init() {}
        init(_ d: [String: Any]) { on = d["on"] as? Bool ?? false; found = d["found"] as? Bool ?? true; rows = (d["rows"] as? [[String]] ?? []).filter { $0.count == 2 }; options = d["options"] as? [String: Bool] ?? [:] }
    }
}

/// under Button: what it has to tell
struct AddOnSection: View {
    @ObservedObject var c: Connections
    let kind: String
    var body: some View {
        if let (a, b) = AddOn.of(kind) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(c.addons[a.id]?.rows ?? [], id: \.self) { r in Row(name: r[0]) { Text(r[1]).monospacedDigit() } }
                ForEach(a.options ?? [], id: \.id) { o in
                    Switch(o.name, c.addons[a.id]?.options[o.id] == true) { c.addon(a.id, option: o.id, $0) }.padding(.top, 8)
                    if let n = o.note { Note(n).padding(.top, 2).padding(.bottom, 12) }
                }
                if let t = b.about { Text(t).foregroundStyle(.white.opacity(0.6)).fixedSize(horizontal: false, vertical: true) }
            }.padding(.bottom, 10)
        }
    }
}
