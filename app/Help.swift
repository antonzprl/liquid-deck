// The help page in the settings: answers to search, most of them with a way straight to what they are about.
import SwiftUI

struct Answer: Identifiable {
    let id, group, title: String, lines: [String]
    var words = ""                                            // also found by these
    var go: (String, (Studio) -> Void)?
    static let groups = ["Getting Started", "Buttons and Pages", "Looks", "Screensaver", "Music and Apps", "If Something Doesn’t Work"]
    private static func settings(_ t: Topic, _ n: String) -> (String, (Studio) -> Void) { (n, { $0.openSettings(t) }) }
    static let all = [
        Answer(id: "first", group: groups[0], title: "Set up my Stream Deck", lines: ["Quit Elgato’s app, only one app can use the Stream Deck at a time.", "Plug it in, then allow Input Monitoring when macOS asks.", "The tutorial shows you the rest in about three minutes."], words: "start begin connect tour", go: ("Start the Tutorial", { $0.showTour() })),
        Answer(id: "access", group: groups[0], title: "Which permissions does it need?", lines: ["Input Monitoring is needed: without it, the keys stay dark.", "Accessibility is for buttons that press keys for you, like Play/Pause, hotkeys and Move Window. Without it, the others still work."], words: "privacy security allow macos", go: settings(.general, "Show Permissions")),
        Answer(id: "elgato", group: groups[0], title: "Bring my pages from Elgato’s app", lines: ["Export a profile in Elgato’s app, then choose Import Elgato Profile… at the bottom of the page settings.", "Plugins work if they are open. Those from Elgato’s Marketplace are often encrypted, then only Elgato’s app can run them."], words: "import profile plugin", go: ("Import a Profile…", { $0.raise(); $0.chooseElgatoProfile() })),
        Answer(id: "model", group: groups[0], title: "Use another Stream Deck", lines: ["Click its name at the top of the window. Each model keeps its own pages.", "You can set up a model before you own it."], words: "xl plus mini neo classic", go: settings(.deck, "Show My Stream Decks")),
        Answer(id: "add", group: groups[1], title: "Add, move and delete buttons", lines: ["Drag a button from the left onto a key, or click the + on an empty one.", "Drag it to another key to move it, or onto a page below.", "The Delete key removes the chosen button. ⌘Z brings it back."], words: "new remove copy paste undo drag"),
        Answer(id: "more", group: groups[1], title: "Several actions on one key", lines: ["Click the button. Press, Hold and Press Twice can each do something else.", "Choose Several Steps to do things one after another."], words: "multi action hold double macro"),
        Answer(id: "pages", group: groups[1], title: "Switch between pages", lines: ["Click a page below the Stream Deck, or press ⌥⌘ with the arrows.", "On the Stream Deck, the touch points of the Neo or a Page Link button take you there.", "Open with App in the page settings opens a page together with an app."], words: "folder profile automatic"),
        Answer(id: "dials", group: groups[1], title: "Set up the dials", lines: ["Click a dial to choose what it does.", "Below that, Look has big bars, your own colors, the size of the text and text that moves."], words: "knob slider plus volume strip"),
        Answer(id: "window", group: groups[1], title: "Move a window to another display", lines: ["Add Move Window. It moves the window you are working in to the next display, or always to the one you choose.", "It needs the Accessibility permission."], words: "monitor screen"),
        Answer(id: "ipad", group: groups[1], title: "Use my iPad as a display", lines: ["Add iPad Display. A press connects your iPad, another one disconnects it.", "The iPad must be nearby, connected to the internet, with the same Apple Account. Apple has no official way for this, so an update of macOS can break it."], words: "sidecar second screen"),
        Answer(id: "wall", group: groups[2], title: "Use my own wallpaper or video", lines: ["Click beside the Stream Deck, then Add… below the wallpapers.", "Pictures can be JPEG, PNG or HEIC. GIFs and videos (MP4, MOV) move, without sound."], words: "background animated photo gif format"),
        Answer(id: "bubbles", group: groups[2], title: "Bubbles or odd shapes behind an icon", lines: ["The glass bends the wallpaper. If a hard edge lies right behind a key, strong glass curls it into a bubble.", "Click the button, then Style, Own Glass, and set Bending to 50 % or less. For all buttons, do the same under Glass in the page settings.", "A wallpaper without hard edges helps too."], words: "blob distortion bending crystal"),
        Answer(id: "theme", group: groups[2], title: "Give a whole page one look", lines: ["Click beside the Stream Deck, then Themes at the top of the page settings.", "A theme changes wallpaper, glass, icons, dials and lights together, on this page or on all of them. Your buttons, names and own icons stay.", "Remove Theme brings back how it looked before."], words: "theme design color neon"),
        Answer(id: "icons", group: groups[2], title: "Use my own icons and icon packs", lines: ["Click a button. Picture… takes PNG, JPEG, HEIC, SVG and GIF files, All… also shows the icon packs Elgato’s app has installed.", "A pack with a lock is encrypted, only Elgato’s app can open it.", "The + below My Icons opens the icon editor."], words: "symbol logo pack marketplace format"),
        Answer(id: "name", group: groups[2], title: "Hide the name on a button", lines: ["Click the button and clear the field Name.", "A button of Wave Link shows the name of its channel. Turn off Show on the Button to hide it."], words: "label text title channel"),
        Answer(id: "saver", group: groups[3], title: "Choose a screensaver", lines: ["Pick one in the settings. For the built-in ones, Adjust below changes colors, speed and more.", "Most of them have Combine With under Adjust: cherry blossoms falling in front, or everything in pixel art.", "Add Your Own… takes JPEG, PNG, HEIC, GIF, MP4 and MOV."], words: "format video clock drops silk neon pixel", go: settings(.saver, "Show Screensavers")),
        Answer(id: "starts", group: groups[3], title: "The screensaver doesn’t start", lines: ["At first it waits until nobody uses the Mac and the Stream Deck. If you work on the Mac, it doesn’t come.", "To see it while you work, set Starts When to Stream Deck Unused.", "It also waits while the focus timer or dictation is running.", "If Turn Off When Away comes first, the keys go dark instead."], words: "never activation wait", go: settings(.saver, "Show Screensavers")),
        Answer(id: "dark", group: groups[3], title: "Turn the keys off when I’m away", lines: ["Set Turn Off When Away in the settings under Stream Deck. The first press turns them back on and does nothing else."], words: "sleep black dim", go: settings(.deck, "Show Brightness")),
        Answer(id: "music", group: groups[4], title: "Spotify, Apple Music and Cider", lines: ["Each has a button of its own: it shows the cover, a press plays or pauses, and holding it skips.", "Spotify on this Mac and Apple Music need no login. macOS asks once if Liquid Deck may control Music.", "If the button of Cider says Token, make one in Cider’s settings and paste it under Connections."], words: "song playback token login", go: settings(.connections, "Show Connections")),
        Answer(id: "wave", group: groups[4], title: "Wave Link", lines: ["Turn it on under Connections. Then there are dials for its channels, and buttons that mute one or add the app in front to one."], words: "elgato audio channel mute microphone", go: settings(.connections, "Show Connections")),
        Answer(id: "claude", group: groups[4], title: "Dictate and use Claude", lines: ["Turn on Dictate anywhere in the Claude app first. Then hold Dictate Anywhere and speak, or hold Ask Anywhere and say what Claude should write.", "The usage of your plan is optional, under Connections."], words: "voice speech ai usage limit", go: settings(.connections, "Show Connections")),
        Answer(id: "axolotl", group: groups[4], title: "What the Axolotl does", lines: ["It is a button that shows what Claude Code is doing: reading, testing, finished, or waiting for you.", "Turn it on under Connections. It only hears the kind of work, never your commands, files or messages.", "Hold it to let it out, and hold it again to call it back. With Stay in Its Key it never visits your other buttons."], words: "pet animal character agent ai", go: settings(.connections, "Show Connections")),
        Answer(id: "blank", group: groups[5], title: "The Stream Deck stays dark", lines: ["Quit Elgato’s app.", "Check that Liquid Deck is on under Input Monitoring in System Settings.", "Unplug the Stream Deck for five seconds. That also helps if the brightness doesn’t change."], words: "black nothing brightness connect", go: ("Open System Settings", { _ in Access.ask("ListenEvent") })),
        Answer(id: "keys", group: groups[5], title: "Hotkeys or media keys do nothing", lines: ["They need the Accessibility permission.", "If it is already on, remove Liquid Deck there with the minus button, open it again and allow it once more."], words: "accessibility shortcut", go: ("Open System Settings", { _ in Access.ask("Accessibility") })),
        Answer(id: "slow", group: groups[5], title: "My Mac gets warm or slow", lines: ["Moving wallpapers cost the most, a still one costs almost nothing.", "Low Power in the settings makes everything calmer. The glass stays."], words: "battery cpu performance fan", go: settings(.general, "Show Performance")),
        Answer(id: "update", group: groups[5], title: "Get the newest version", lines: ["Click Check Now under Updates. Your pages and settings stay, and a copy of them is made first."], words: "upgrade download", go: settings(.updates, "Show Updates")),
        Answer(id: "report", group: groups[5], title: "It still doesn’t work", lines: ["Report it. You see the whole text before anything is sent, and names and folders are taken out."], words: "bug problem contact", go: ("Report a Problem…", { $0.report() }))]
    static func found(_ q: String) -> [Answer] {
        let w = q.lowercased().split(whereSeparator: \.isWhitespace); if w.isEmpty { return all }
        return all.filter { a in let t = ([a.title, a.words, a.group] + a.lines).joined(separator: " ").lowercased(); return w.allSatisfy { t.contains($0) } }
    }
}

struct HelpPage: View {
    @ObservedObject var s: Studio
    private let blue = Color(hex: "#64b5ff")
    var body: some View {
        Button { s.showTour() } label: {
            HStack(spacing: 13) {
                Image(systemName: "graduationcap.fill").font(.system(size: 22, weight: .semibold)).frame(width: 44, height: 44).background(Color(hex: "#0a84ff").gradient, in: .rect(cornerRadius: 12, style: .continuous))
                VStack(alignment: .leading, spacing: 2) { Text("Tutorial").font(.system(size: 14, weight: .semibold)); Text("Learn everything important in about three minutes").foregroundStyle(.white.opacity(0.6)) }
                Spacer(minLength: 0); Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(.white.opacity(0.5))
            }.padding(13).background(.white.opacity(0.07), in: .rect(cornerRadius: 16, style: .continuous)).contentShape(Rectangle())
        }.buttonStyle(.plain)
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass").foregroundStyle(.white.opacity(0.55))
            TextField("Search Help", text: $s.asked).textFieldStyle(.plain)
            if !s.asked.isEmpty { Button { s.asked = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.white.opacity(0.5)) }.buttonStyle(.plain).accessibilityLabel("Clear search") }
        }.padding(.horizontal, 12).frame(height: 32).background(.black.opacity(0.22), in: .capsule)
        let l = Answer.found(s.asked)
        if l.isEmpty { Note("Nothing about “\(s.asked)”. Try another word, or report a problem below.") }
        ForEach(Answer.groups, id: \.self) { g in
            let part = l.filter { $0.group == g }
            if !part.isEmpty {
                VStack(alignment: .leading, spacing: 7) {
                    Text(g).title()
                    VStack(spacing: 0) { ForEach(part) { a in row(a); if a.id != part.last?.id { Rectangle().fill(.white.opacity(0.09)).frame(height: 1).padding(.leading, 13) } } }.background(.white.opacity(0.07), in: .rect(cornerRadius: 16, style: .continuous))
                }
            }
        }
    }
    private func row(_ a: Answer) -> some View {
        let open = s.answer == a.id
        return VStack(alignment: .leading, spacing: 9) {
            Button { withAnimation(.snappy) { s.answer = open ? nil : a.id } } label: {
                HStack { Text(a.title).fontWeight(.medium); Spacer(minLength: 8); Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold)).foregroundStyle(.white.opacity(0.5)).rotationEffect(.degrees(open ? 180 : 0)) }.contentShape(Rectangle())
            }.accessibilityValue(open ? "Open" : "Closed")
            if open {
                ForEach(a.lines, id: \.self) { Note($0) }
                if let g = a.go { Button(g.0) { g.1(s) }.foregroundStyle(blue).fontWeight(.medium) }
            }
        }.buttonStyle(.plain).padding(13)
    }
}
