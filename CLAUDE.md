# How Neo Keys works

Two programs. The **app** (Swift, `app/`) owns the Neo over USB, the window and the live glass. The **engine** (Node, `engine/src/`) decides what each button shows and does. They talk over a local WebSocket with messages like `willAppear`, `keyDown` and `setImage`. The engine starts a **helper** (`engine/helper.swift`) that draws texts and symbols and watches the microphone, the sound output and the app in front.

| File | What it does |
| --- | --- |
| `app/main.swift` | Start, menus, who owns the Neo, test commands |
| `app/Link.swift`, `Painter.swift` | USB packets, pictures for the Neo, the simulated Neo |
| `app/Deck.swift` | Pages and presses: tells the engine what is on the page |
| `app/Model.swift` | The layout, its file, undo, the list of buttons (`Kind.list`) |
| `app/LiquidGlass.swift`, `GlassRoom.swift` | Live glass, photographed from a window outside the screen |
| `app/Glass.swift` | Calculated glass, used if the live one does not work |
| `app/Walls.swift`, `Scenery.swift` | Wallpapers, the sun, drawing the built-in wallpapers |
| `app/Connections.swift` | Spotify, Claude, permissions |
| `app/Window.swift`, `Studio.swift`, `Inspector.swift`, `GlassPanel.swift`, `Infobars.swift` | The window |
| `engine/src/engine.js` | Logic of all buttons and the Infobar |
| `engine/src/look.js` | What lies on the glass, as layers for the helper |
| `engine/src/claude.js` | Status line and hooks for Claude Code |

## Rules

- New fields in `Layout`, `Page` and `Key` must be optional, or old layout files can't be read.
- Never read or store a Claude login. Usage comes only from Claude Code itself: the status line, or the optional check in `claude.js`.
- Change `~/.claude/settings.json` only when the user flips a switch, and restore it exactly.
- Nothing personal in the code: no names, places or paths of one person. User data belongs in the data folder.
- No pictures by others in this project. Built-in wallpapers are drawn by `Scenery.swift`.
- Look like Apple made it: dark, SF Symbols semibold, SF Pro, Apple's system colors.
- Run `./neo test` before every commit, and look at the pictures in `.test/`.

## Trying things

`./neo try NAME < commands.txt` runs commands on a simulated Neo. For example `down 5`, `up 5`, `snap NAME` (picture of the Neo), `window`, `shot NAME` (picture of the window), `wait 1`. All of them are in `listenForTestCommands` in `app/main.swift`.
