# How Liquid Deck works

Two programs. The **app** (Swift, `app/`) owns the Neo over USB, the window and the live glass. The **engine** (Node, `engine/src/`) decides what each button shows and does. They talk over a local WebSocket with messages like `willAppear`, `keyDown` and `setImage`. The engine starts a **helper** (`engine/helper.swift`) that draws texts and symbols and watches the microphone, the sound output and the app in front.

| File | What it does |
| --- | --- |
| `app/main.swift` | Start, menus, who owns the Neo, test commands |
| `app/Board.swift` | The Stream Deck models: keys, USB numbers, sizes, what each one has |
| `app/Knobs.swift` | Dials and the touch strip of the + models, and how each field looks (`KnobLook`) |
| `app/Screens.swift` | Moves the window in front to another display (`Screens`), connects an iPad as one (`Sidecar`) |
| `app/Decks.swift` | Choosing a Stream Deck in the window |
| `app/Link.swift`, `Painter.swift` | USB packets, pictures for the deck, the simulated deck |
| `app/Deck.swift` | Pages and presses: tells the engine what is on the page |
| `app/EngineHost.swift` | Starts the engine and passes messages between it and the app |
| `app/Model.swift` | The layout, its file, undo, the list of buttons (`Kind.list`) |
| `app/Apps.swift` | Buttons that open an app: its real icon as the key, Handoff through the Dock, and `outline`, the shape of every key |
| `app/Looks.swift` | An app's icon as Dark, Clear or Tinted, drawn by macOS |
| `app/Pictures.swift` | Your own pictures and Elgato's: a copy in the data folder and a glass version without the background |
| `app/Icons.swift` | Your own icons: what one is made of (`Icon`, `IconPart`, `IconLayer`, `Fill`), the list of them, `Icons.face`, the icon a button wears |
| `app/IconRender.swift` | Draws them on the graphics chip the way Apple does |
| `app/IconDesk.swift`, `IconEditor.swift` | The icon editor: what you are working on and its undo; how it looks |
| `app/IconFile.swift` | Reads and writes `.icon` files of Apple's Icon Composer |
| `app/Packs.swift` | Icon packs: the ones Elgato's app has (only read) and added ones (`icon-packs/`), reading them, unpacking a ZIP safely (`Zip`), their part of the icon picker |
| `app/ElgatoImport.swift` | Reads Elgato profiles and turns Elgato's actions into ours |
| `app/Plugins.swift`, `PluginPanel.swift` | Runs Elgato plugins over Elgato's WebSocket protocol, and shows their settings pages |
| `app/LiquidGlass.swift`, `GlassRoom.swift` | Live glass, photographed from a window outside the screen |
| `app/Glass.swift` | Calculated glass, used if the live one does not work |
| `app/Walls.swift`, `Scenery.swift` | Wallpapers, the sun, drawing the built-in wallpapers (Living Sky too) |
| `app/NeonSunset.swift` | The wallpapers Neon Sunset (still) and Living Sunset (moving) |
| `app/Motion.swift` | Wallpapers that move: draws frames, cuts them for the glass room, the window and the touch lights |
| `app/Saver.swift` | Screensavers: draws the whole deck on the graphics chip, cuts it like a wallpaper, sends it to the deck and shows it in the window |
| `app/Painted.swift`, `PaintedShaders.swift` | The screensavers Blossoms, Neon City, Pixels and Clockwork: where petals and gears are, and the shaders that paint them |
| `app/SaverLook.swift` | What can be adjusted for each built-in screensaver, and its panel in the settings |
| `app/OwnSaver.swift` | Your own screensavers: copies a picture or video into `my-savers/`, small and without sound; `Film` reads it frame by frame |
| `app/Connections.swift` | Spotify, Apple Music, Cider, Claude, permissions |
| `app/Power.swift` | Full or low power: what speaks for it, and measuring how fast this Mac draws |
| `app/Report.swift` | Report a Problem: takes everything private out of the logs (`Tidy`), reads crash files, fits it into a link to a new GitHub issue |
| `app/Updates.swift` | Looks for a new version, checks it, replaces the app and undoes that if it does not start; `Backup` copies what is yours, `Safe` reads small files |
| `tools/stats.js` | Downloads and visitors as GitHub counts them (`./neo stats`), saved in a folder of its own, not in the app's data |
| `tools/clip.sh`, `app/Record.swift` | Films the window for the moving picture in the README |
| `docs/logo/` | The logo: `shape.py` draws its outline and writes `LiquidDeck.icon`, `name.swift` the logo with the name, `banner.py` (Blender) and `title.swift` the big glass one. The name is set in Inter, which is free for logos; the app itself uses SF Pro |
| `tools/keys.js` | The certificate and the key for releases, both only in the keychain |
| `app/Settings.swift` | The settings and their file, the topics General, Stream Deck and Help, and the parts panels are made of (`Card`, `Switch`, `Note`, `Dot`) |
| `app/Window.swift`, `Studio.swift`, `Inspector.swift`, `GlassPanel.swift`, `Infobars.swift` | The window. Right side: Button (what it does, name, icon) and Style (colors, glass) |
| `app/Handy.swift` | Copy and paste, the keyboard, moving buttons to other pages, things dropped from Finder, and `missing`: what a button still needs |
| `app/Picker.swift` | The panel at an empty key, the list of apps on this Mac, what is suggested |
| `app/SettingsWindow.swift` | The window of the settings and its topics (`Topic`), asking for permissions (`Access`) |
| `app/Welcome.swift` | The welcome for new people and the ready-made pages (`Starter`) |
| `app/Tilt.swift` | Try in 3D: the deck in space, turned with the mouse, its keys go down, its dials turn |
| `app/Solid.swift`, `Render.swift`, `Shader.swift` | The solid decks: their shapes in millimetres, and the Metal renderer with a small ray tracer for the clear keys |
| `docs/render/neo.py` | The same decks in Blender, for the pictures in the README |
| `engine/src/engine.js` | Logic of all buttons and the Infobar |
| `engine/src/look.js` | What lies on the glass, as layers for the helper |
| `engine/src/spotify.js`, `volume.js` | The Spotify app on this Mac (works without a login), the Mac's volume |
| `engine/src/players.js` | Apple Music (AppleScript) and Cider (its HTTP interface on this Mac): song, cover, play, skip, volume. `player` in `engine.js` is what all three music apps share |
| `engine/src/wavelink.js` | Elgato Wave Link: volume, mute and sound level of its channels, and the app in front, over its local WebSocket |
| `engine/miclevel.swift` | Small app of its own that measures the microphone level for the waveform |
| `engine/src/claude.js` | Status line and hooks for Claude Code |
| `app/AddOns.swift`, `engine/src/addons.js` | Add-ons: buttons of your own in the data folder, which stay with every version |

## Rules

- New fields in `Layout`, `Page` and `Key` must be optional, or old layout files can't be read.
- Never read or store a Claude login. Usage comes only from Claude Code itself: the status line, or the optional check in `claude.js`.
- Change `~/.claude/settings.json` only when the user flips a switch, and restore it exactly.
- Nothing personal in the code: no names, places or paths of one person. User data belongs in the data folder. The exceptions are the address of this repository in `Report.home`, the Ko-fi page and the public user names of helpers in `CreditsCard` (`Settings.swift`; the Ko-fi page is also in `README.md` and `.github/FUNDING.yml`).
- Never write names of apps, devices, files or people into a log, and never an answer that can hold a login. What a report contains is public: `Tidy` takes private things out, but it is the second line of defence.
- The app never sends a report itself. It opens the browser with exactly the text the window shows.
- No pictures by others in this project. Built-in wallpapers are drawn by `Scenery.swift`.
- Look like Apple made it: dark, SF Symbols semibold, SF Pro, Apple's system colors.
- Tests, as much as the change needs:
  - Only docs (`README.md`, `docs/`, `CLAUDE.md`): none.
  - Code: one full `./neo test` per commit, when the change is finished, and look at the pictures in `.test/` it affects. While working, try only the part you change (`./neo try`). After a failure, fix it and run all of it again.
  - A release: a full `./neo test` on exactly the commit that goes out, even if only the version changed, and look at all the pictures. It includes the tests of updating (`./neo updates`).

## Releases

`./neo release` builds the download into `build/release/`: Node inside (`Contents/Helpers/node`, version and checksum are in `neo`), signed with the project's own certificate "Liquid Deck". Never put `./neo build`'s app online: it has no Node and knows the path of yours, and without the project's certificate its signature names the owner of the certificate. On the Mac that has the project's certificate, `./neo build` signs with it too (2.29.1): then both copies are the same app for macOS, keep the same permissions, and your own one can update itself (`Updates.ownBuild` looks at the certificate). Everything is compiled for macOS 26 (`-target` in `neo`); without that it only starts on the macOS it was built on.

`docs/news.txt` (first line: the version) is what people read before they update. `./neo release` also writes `update.json`, the signed note about the ZIP, and the same ZIP a second time as `Liquid-Deck.zip`. All three belong into the release on GitHub: the README links to `releases/latest/download/Liquid-Deck.zip`, the updater takes the one with the version, so `./neo stats` can tell new people from updates. Without `Liquid-Deck.zip` in the newest full release the download button is a 404. The app reads `releases/latest/download/update.json`, which skips betas. With Also Betas it takes the highest version from GitHub's list of releases that has an `update.json`, so a full release needs a higher number than the betas before it.

Every release shows its most important visible changes in pictures, right below the line about them in the text on GitHub: one to three, before and after if something looks different now. Take them from the version that goes out (`shot`, `snap`, `NEO_ZOOM=2`, `--savers`, `--solid`) with made-up content, never from somebody's own deck, and look at each one. They lie in `docs/releases/VERSION-NAME.jpg` (1600 wide, under 400 KB) and are linked with the tag, `https://raw.githubusercontent.com/antonzprl/liquid-deck/vVERSION/docs/releases/…`, so they stay as they were. Not as files of the release: `./neo stats` counts those as downloads. If nothing visible changed, the text says so instead.

The certificate and the update key live in the keychain (`tools/keys.js make` creates them once, `backup FOLDER` saves them). Never make new ones while people use the app: without the old key no copy accepts an update any more, without the old certificate macOS asks everyone for the permissions again. macOS remembers an app by its ID and certificate; the ad hoc signature up to 2.25 was a new app every time.

## Updates

The app downloads the ZIP, checks the signed note, the size, the fingerprint, the version inside and the certificate, and starts itself a second time with `--swap`. That one waits until the app is gone, copies pages and settings (`Backup`), lets both apps change places in one step (`renamex_np`) and opens the new one. The new one writes `update/ok` after five seconds. If that doesn't come within a minute, everything is undone and `update/undone` tells the old version why. A version built without the project's certificate only says that there is something new. `tests/update.js` plays all of it with made-up apps (`./neo updates`), `tests/past/` are files older versions wrote.

Install Automatically (`Prefs.alone`, off by default, 2.29.0) does the same without a click: `App.free` says whether nobody is there, `Updates.alone` is called every second then. `Updates.due` is two days after this Mac first heard of the version (`Prefs.since`), so a bad release can still be taken back: right before, it asks GitHub again whether the version is still on offer. Take a bad one back quickly by deleting the release, or by publishing a higher version, which starts the two days anew. A download that finishes while someone is there waits (`ready`). The new version starts with `--quiet`: no window, not in front, and a deck that was dark goes dark again. `Prefs.did` is what you read afterwards, `Prefs.failed` is never installed without a click again, or the app would restart over and over.

A new file with something of the user in the data folder is copied by itself. What can be made again, or breaks when it is old, belongs into `Backup.skip`. Read and write small files with `Safe`.

## Trying things

`./neo try NAME < commands.txt` runs commands on a simulated Neo. For example `down 5`, `up 5`, `snap NAME` (picture of the Neo), `window`, `shot NAME` (picture of the window), `wait 1`. All of them are in `listenForTestCommands` in `app/main.swift`.

`NEO_BOARD=xl ./neo try NAME` simulates an XL (also `classic`, `mini`, `plus`, `plusxl`). `board xl` plugs in another model while it runs, `choose xl` picks it in the window without plugging it in, `try on` makes clicks press buttons. Keys count row by row from 0; on the Neo 8 and 9 are the touch points. `at 7` clicks a key where it is in space, `at d0` a dial, `at s0` its field on the touch strip, `around 2 85` drags around a dial by so many degrees, `tilt` prints how the deck is held. `icon new 5` opens the icon editor for a key, the other things it can do are in `icon` in `app/main.swift`. `turn 0 3` turns the first dial, `push`/`pull`, `tap X` and `flick X X2` are the other things a + reports, `strip` prints what its fields show. Look at the pictures before saying something looks right.

## Common changes

- **New button:** add a `Kind` to the list in `Model.swift`. Without engine code it does one fixed action (`first:`). With a face of its own: its action name in `Kind.engine`, the face in `look.js`, the logic in `engine.js`.
- **New button that needs setting up first:** add it to `needsSetup` in `Deck.swift`, `setUp` in `Studio.swift`, and say in `missing` (`Handy.swift`) what it needs.
- **What people type to find a button:** `Kind.words` in `Model.swift`, for words that are neither in its name nor in its description.
- **New ready-made page:** `Starter.all` in `Welcome.swift`. Only what macOS always has or what `other` finds on this Mac, and look at it on every model.
- **New action for a press:** `Actions.swift`, its settings in `ActDetail` (`Inspector.swift`).
- **New glass setting:** a property in `GlassLook`, read it in `init(from:)`, use it in `GlassLayer.show` or `SceneLayer.show`, add a `Dial` in `GlassPanel.swift` and a value in `tests/restart.txt`.
- **New kind of layer in an icon:** its picture in `IconArt.piece`, a tile in `LayerList`, its settings in `LayerSettings`. `IconFile.write` turns everything that is not a picture into a PNG.
- **Something changes how icons are drawn:** raise `IconRender.version`, or the saved pictures stay the old ones.
- **New line in a log, or a new field someone can type into:** think of the report. Add an example with a made-up name to `tests/report.py` (`SECRET` lists what must never come out), and the field's key to `Tidy.typed`.
- **Something new for add-ons:** a function in `make` (`engine.js`), a use of it in `tests/addon/addon.js`. `hear NAME …` sends an add-on what a program on this Mac would, `addon NAME on` flips its switch.
- **New setting:** an optional field in `File` in `Settings.swift`, a property in `Prefs`, a row in the topic it belongs to (`GeneralSettings`, `DeckSettings` and so on). A new topic: a case in `Topic`. Only what belongs to this Mac: what belongs to pages goes into `Layout`.
- **Something new that moves or costs time:** ask `Power.low` (the engine: `conf.calm`) and do less there. The glass itself never changes.
- **New Infobar:** `BarKind.all` and its preview in `Infobars.swift`, the face in `infobarExtra` (`look.js`), the choice in `drawBar` (`engine.js`).
- **New job for a dial:** `Knob.all`, `faces` and `target` in `Knobs.swift`; `Deck.dial` if the app does it itself, otherwise `tellStrip` and `dial` in `engine.js`.
- **New connection:** `Connections.swift` for the switch, `neoConfig` and `neoState` for the messages between app and engine. Off by default, and say what it costs or changes.
- **New built-in wallpaper:** `Scenery.looks` and `Walls.builtIn`. One that is not made of hills: `Scenery.picture` and the list in `Scenery.make`. Only a changed picture needs a higher `Scenery.version`, a new one does not: other models cut it on the first use, and the build draws all of them again when `Scenery.swift` or `NeonSunset.swift` changed (another file that draws belongs into `walls` in `neo`).
- **New wallpaper that moves:** its id starts with `live-`. Add it to `Walls.builtIn` and `Scenery.moving`, its frames per second in `Scenery.fps`, a still picture in `Scenery.picture`, and what draws it in `Scenery.mover` (a `Mover`, like `LivingSky`: cache what changes slowly, draw only the moving parts per frame). Everything else (glass room, window, touch lights, pausing) comes from `Motion`. `tests/motion.txt` checks it.
- **New screensaver:** `Saver.all`, a function in its shader and its number in `scene` (0 is the first one). `u.rise` goes from 0 (only the wallpaper) to 1 while it begins. `LiquidDeck --savers FOLDER MODEL WALLPAPER` draws pictures of all of them, with a look like `'{"frost":0.5}'` at the end adjusted (with `NEO_FAKE` and `NEO_WALLS`, or it writes into your real data folder). `tests/saver.txt` checks it.
- **New painted screensaver:** `Painted.kinds`, its shader in `Painted.source` (`back`, and `thing` for what lies on top), its case in `Painted.draw`, its colors in `SaverLook.painted`. Everything has to repeat after `Painted.loop` seconds: angles through `turn(n, t)` with a whole n, places wrapped after a whole number of steps. `--savers FOLDER MODEL WALLPAPER '{}' neon` draws only that one and prints what it costs the chip (`CHIP`, no more than Drops) and whether it jumps (`LOOP`). `tests/painted.txt` checks them.
- **New slider for a screensaver:** an optional field in `SaverLook`, a `Part` in `shape`, `glass` or `wall` with today's look as `home`, a float in `Look` (Swift and shader, same order) set in `Saver.frame`. With nothing adjusted the picture must stay the same: compare `--savers` before and after, a few values may be off by up to 4 of 255 from rounding. `saver set frost 0.5` sets one in a test.
- **New model:** an entry in `Board.swift` with its measures, and what is different about its case in `Solid.init`. `LiquidDeck --solid FOLDER [MODEL [YAW PITCH]]` draws the solid decks alone, which is the fastest way to see a change. If it speaks another USB protocol or wants other pictures, also `packets`, `DeckDevice` and `Painter`. Add it to `tests/`.
- **The shape of the other models:** only in `Board.swift` and `Solid.swift`. `--solid` also writes them as `MODEL.json`, and `neo.py` builds them from that.
- **The shape of the Neo:** `Solid.swift` for the app and `docs/render/neo.py` for Blender have the same numbers, measured on photos of a real one. Change both. In the app it floats, so its stand is folded in: a plate on the back (`Solid.plate`), above it the slot for the cable, which the shader draws with depth (`SLOT`). In Blender it stands and has no slot. One Blender at a time: several at once corrupt each other's pictures.
- **The app's own icon:** `docs/logo/LiquidDeck.icon`. `app/Assets.car` (all styles) and `app/LiquidDeck.icns` are made from it and part of the project, because only full Xcode can make them: `xcrun actool docs/logo/LiquidDeck.icon --compile app --platform macosx --minimum-deployment-target 26.0 --app-icon LiquidDeck --output-partial-info-plist /tmp/icon.plist`. The pictures of it for the logos come from `ictool`.
- **New Swift file:** put it in `app/`, it is included automatically.
- **Another Elgato action in the import:** `act` in `ElgatoImport.swift`, and a case in `tests/elgato/` (made-up profile, never a real one).
- **Another message of the plugin protocol:** `fromPlugin` or `fromPI` in `Plugins.swift`; `tests/plugin/` is a small plugin of our own that tests the host.

## Models

One deck at a time. `Board.now` is the model in use, only `App.use` changes it. It doesn't have to be plugged in: the window and the engine run without one. A model you chose stays until another one is newly plugged in, or the window closes while a different one is there. Every model has its own layout file, its own `GlassRoom` and its own cut of the wallpapers (`walls-xl/`, made on the first use; the Neo's are made by the build). Never write 8, 4 or 2 for keys, columns or rows: ask `Board.now`. Only the Neo is tested here. An owner reported in December 2026 that everything works on a real XL, all others were tested only on simulated ones so far. They follow Elgato's USB documentation. The engine only reports what a dial is worth (`neoStrip`), the app draws the strip, because it moves with every turn. The outside of every case is Elgato's number. Where keys, strip, dials and trough lie was measured on Elgato's product pictures with the perspective taken out, for the + in the 3D view of Elgato's shop, which shows it 1.86 % too large. Estimated are the backs, how thick the slabs are, the distance between the dials of the + XL, and how far keys stick out. Elgato's logo on the face is left out on purpose. A row is always 126 key units, so `Board.mm` differs from model to model. The Mini speaks its own language (`Mini` in `Link.swift`): its picture format follows two drivers that are in use, because Elgato's text describes the turning differently.

## Add-ons

A folder in `addons/` in the data folder with an `addon.json` (what its buttons are called) and an `addon.js` (what they do). `AddOns.swift` reads the first before the layout, `engine/src/addons.js` runs the second; how both look stands at the top of `addons.js`. They belong to the user: they are never part of the project or a release, `Backup` copies them, and they work with every version from 2.38.0 on.

What the engine hands over (`make` in `engine.js`) is a promise: only add to it, never change or remove something, or the add-ons break with an update. `tests/addon/` is a made-up one that uses it. If something really has to change, raise `api` in both files and keep the old one working.

An add-on may lay something over any key (`visit`), in front of its icon or behind it, and move that icon (`hosted` in `engine.js`). It never presses a button. The button below knows nothing of it and works as always. The picture without the visitor is sent twice, because the first may meet a frame that is still on its way.

An add-on runs with the rights of the app, like an Elgato plugin. Nothing installs one: whoever wants one puts it there. A mistake in one is caught; the details go into `log.txt` in its own folder, never into our log.

## Low power

`Power.why` says why it is on, nil means full. In Automatic: macOS Low Power Mode, a hot Mac, the battery (if chosen), or a Mac that is too slow. Too slow is measured, never guessed from the model: `Power.measure` draws the solid deck in use unseen for a quarter of a second, 1.5 s after the window opens (more than 10 ms a frame, twice in a row), and `Motion` looks at how long its own frames take (more than 40 ms). If even the simple Neo takes more than 20 ms, Try stays flat. Opening the window measures again.

Measured on an M5 with a simulated deck: Living Sky takes 11 % of a core all the time and 13 % with the window open, the screensaver Drops 13 %, a press 15 to 39 % while it moves, a quiet deck under 1 %. The simple Neo (`LIGHT` in `Shader.swift`) calculates the clear keys once per pixel instead of four times and takes about half as long. Try costs nothing while the deck stands still.

A simulated deck never listens to the Mac it runs on. `power low`, `sign hot 1`, `sign frame 25`, `prefer rest 5` and `away 400` play it instead, `powered` prints the result, `gpu 2` times the solid deck (`tests/power.txt`).

"Turn Off When Away" (settings, Stream Deck) uses the same black as when the Mac sleeps (`Painter.sleep`). The first press only wakes the deck. The focus timer and dictation count as someone being there, dictation for ten minutes at most: another program (Wave Link) can keep the microphone on, and then the engine never hears the end of it (`Deck.why`, `tests/waits.txt`). The log says once what holds the screensaver back ("the screensaver waits").

The screensaver works the same way and comes first: `App.rest` decides, `App.endSaver` ends it. `Painter.cover` keeps everything else away from the deck meanwhile, but remembers it, so the buttons are back at once. Started by hand it stays while the Mac is used. In low power it is one still picture, new when the minute changes.

Every deck also has a sleep timer in its firmware (`Board.nap`, from Elgato's USB documentation) and probably keeps what Elgato's app set. `Painter.stayAwake` switches it off while the deck is ours, or it could go dark in the middle of work. The log says what came of it: "the deck's own sleep timer". What counts is what the deck answers afterwards (`Painter.seconds`), not whether it accepted the command. `Painter.mayNap` gives the old time back when the Mac sleeps or the app lets go.

## The page on GitHub

`README.md` is short on purpose, details are in `docs/connections.md`, `looks.md`, `elgato.md` and `help.md`. Don't promise what the newest full release can't do yet. `tools/clip.sh` makes `docs/demo.webp` from `tests/film/` (pages and commands). `docs/social.jpg` is the preview for links: it only counts once it is uploaded in the settings of the repository, there is no API for it. GitHub keeps visitors for 14 days, `./neo stats daily on` saves them every day.

## Learned the hard way

- `Walls.preview` is the key pictures side by side: the strips between the keys are missing, which shows as hard edges, most of all on the Mini. For choosing a wallpaper there is `Walls.whole`.
- Holding a key of the real deck chooses its button while the window is in front in Edit (`Deck.choose`, `Studio.held`). Whatever is on Hold still runs, only a press that would come with letting go is dropped. In a test the window always counts as in front: hold keys with `try on`, or before `window`.
- Page tabs that are scrolled out of sight still report their place, below the panels. Ask `Studio.strip` before something may land on one.
- A click does not take the cursor out of a text field by itself, and Delete goes there then. Whatever chooses something by a click calls `s.still()`. After the picker at an empty key closes, that takes about 0.4 seconds.
- Never read `NSApp.currentEvent?.clickCount` in a tap: when the event is not a click (VoiceOver, tests), AppKit throws, and every gesture near it stays stuck. Use two `TapGesture`s.
- What stands directly in `.contextMenu { }` is built with every picture of the view, not when the menu opens. 2.33.0 asked for the clipboard that way for every key in every frame. Menus that ask for anything are a view of their own (`KeyMenu`), and what `KeyItem` asks the disk is remembered (`Exists`).
- More simulated decks beside the others make the tests of the 3D view fail for no other reason than load: a new test with a window belongs after the group that runs at once. To see whether a change made something slower, let old and new take turns in the same kind of folder.
- After a popover closes, macOS puts the cursor into the first text field of the window, and Delete goes there: `Studio.still`. `typing` in a test says whether a text field has the keyboard. `picker 5 NAME` photographs the panel of an empty key.
- `parts` in a test lists what VoiceOver finds in the front window with its place, `push! NAME` clicks it. That works without a picture and while the display is off. `shot`, `click` and `push!` take the settings while they are open, `main` closes them.
- A popover is a window of its own and macOS moves it onto the screen, even when ours lies outside: `AwakeWindow.hidePopovers` keeps it clear in tests.
- ⌘C, ⌘V and Delete go to the chosen button only while nobody types and no settings page of a plugin has the keyboard (`NSWindow.typing`). A copied button stays on this Mac and out of clipboard managers: the settings of a plugin can hold a login.
- The welcome comes only when no layout file exists. Until it is over, the deck is not opened without Input Monitoring: opening it makes macOS ask, before we could explain why. macOS likes to restart the app after that permission, `Prefs.welcomed` false makes the welcome go on.
- Small lights mirrored in water (Neon City) turn into noise on keys of 96 pixels, however they are blurred. The wet ground draws every light once more as one soft streak instead (`wet_`). Metal reserves words like `thread`, and an `all` of our own hides its function.
- In Clockwork two gears that touch follow one rule: the place in the tooth of both at the point where they meet adds up to half a tooth (`Painted.mesh` checks it). Teeth have to divide 600, or a wheel would not be back where it began after a loop.
- `./neo try NAME` keeps the settings of the last run with that name. A test that expects standard looks needs `.test/NAME` removed first.
- With `NEO_ZOOM` the mouse of a test doesn't reach the deck in Try. `swing X Y SECONDS` turns it instead.
- "Bubbles" in a key are not in its icon: the glass bends an edge in the wallpaper into a closed loop. From about 50 % Bending down the loop opens into a line.
- The parts in a `Card` have plain buttons. A `Picker` takes that over and loses its arrow, so it looked like text nobody could change: `Menu1` sets the style back.
- The key grid lies at `Board.place`, the case around it at `Board.pad`: never write 24 or 3 for either. On the + the keys are further apart (172) than the strip's fields are wide (160), on the + XL they reach further out than the strip, so `strip.minX` is not 0 there. Since that is so, the cut wallpapers of both lie in `walls-plus-2` and `walls-plusxl-2`, and the old folders are removed after the first new cut.
- The case of a + is one skin around the trough of its dials (`Solid.rings`): rays from the middle of the trough meet every outline at the same angles. Rays too close together show the corners of the outline as hairs in the light, so they keep 0.45 mm distance.
- The holes of the keys are only painted on the case, there is no real hole. The keys of the Classic and the XL stick out so little that a pressed one goes below the case, and the painted black covered it (2.27.0). `blockV` moves its depth towards the eye, not its place on the screen. Look at pressed keys on every model, not only at resting ones.
- A drawing test without the optimizer (`-Onone`) builds in 7 instead of 60 seconds, but the first picture of a + XL takes so long there that a test may look too early.
- Your own screensaver is saved as `own:ID`. A video is read with `AVAssetReader`, not played: a player would keep the Mac's display on. `Film.frame` gets a time that only grows and skips pauses, or it would read minutes of video at once after low power. The first frame of many videos is black, so `still.jpg` is a later one.
- An `AVAssetTrack` doesn't keep its `AVURLAsset`: once that is gone, every import fails with -12780. A composition takes its size from the first track as it is stored, so an upright video from a phone needs `naturalSize` set (`tests/turned.mov`, made by us, is such a clip: HDR, with sound, lying down).
- A link to a new GitHub issue may be about 7,500 characters long, then GitHub refuses it. From about 6,000 on, people who have to log in first lose the text (measured on 2026-12-23). `Report.room` stays below that. `labels=` in the link gives strangers a 404.
- The Neo in Try shows the pictures `GlassRoom` takes for the real one (`Studio.photosNow`), because live glass cannot be turned in space. SwiftUI makes a second, invisible `TiltView` for VoiceOver: only the one with a window may listen for pictures.
- Screenshots in tests fail while the display is off: `caffeinate -d ./neo try NAME`.
- In Edit the case is a picture `Render.front` makes once per model. It lies on top of the keys (`zIndex` 5) and is clear where the displays are. Whatever is dragged or lands has to be above it, whatever belongs in a key below it. Never lay a tint over the clear parts, it changes the colors of the glass.
- Straight from the front the shader cheats on purpose (`flat_`, `u.eye.z` in `Shader.swift`): the displays reach further out so the rounded rims have a picture to bend, and the hollow of the case is deeper. True to size it looked flat. It fades out while Try turns the deck.
- The case hides 1 pixel of the Infobar's display on the left and 7 on the right, so its middle is not the middle of the window in the case. `Studio.barShown`, `Shader.swift` and `docs/render/neo.py` all count with that. The ring around a chosen Infobar lies above the case.
- The studio pictures in the README are the looks `hero` and `close` of `neo.py` (2560 wide, 128 samples, about half a minute each), `app` and `window` (80 samples) show the app. Their displays come from `room` with `NEO_UNIT=8` and `NEO_CLOCK=9:41`, which sets the time in test runs. The two lamps above the face shine only on the case (`on="shell"`): in the clear keys they would wash out the displays. They draw the hollow of the face, without them it looks flat. The keys have their own lamps behind and in front (`on="keys"`), which only their rims can mirror. `NEO_BUILD=1` with a file name at the end saves the scene without rendering, to try out light in an open Blender.
- The clear keys in `neo.py` have a tighter rim (0.5 mm) and a softer dip than `Solid.block`: with a kink at the rim, the tiles below get little hooks at their corners. The app bends the light in its shader and doesn't have that problem.
- All six decks in the README are the look `family`: `NEO_FAMILY` is a folder with a `MODEL.json` for each (from `--solid`) and a `MODEL.png` (from `room`, `NEO_UNIT=4`, `NEO_CLOCK=9:41`), the first argument is the Neo's `MODEL.png`. `NEO_ONLY="plus mini"` builds only these, to look at one. The stands are only a wedge behind each deck, not Elgato's.
- `NEO_ZOOM=2 ./neo try NAME` draws the window twice as big and twice as fine, so `shot` gives a Retina picture on a Mac without a Retina display (`AwakeWindow.enlarge`). The three window buttons are drawn for it, the real ones can't be enlarged. The looks `app` and `window` of `neo.py` put such a picture into the scene, with the view transform `Standard`: the other one makes the window's colors darker than they are.
- The README shows no picture on a desk, on purpose: next to the studio pictures it looked tacky. The looks for it are still in `neo.py`.
- The desk picture needs `NEO_KIT`, a folder with free scans from polyhaven.com (CC0, list at the top of `neo.py`). They are not part of the project, only the finished picture is.
- What made the desk picture look like a photo: soft light from one window, little blur (a phone keeps nearly everything sharp), lint, the display's real pixels, and `develop` in `neo.py`, which does what a phone does with the light. Orange sun, strong blur and clean surfaces looked like a game. `NEO_DEVELOP=1` develops the last raw picture (`OUT.png.exr`) again without rendering, `NEO_EV` makes it brighter or darker.
- The drawing in Try is 1.6 times as big as the deck, and everything flexible beside it in the same `ZStack` grows with it. `PressPad`, which is invisible, covered the switch to Edit and the pages that way, so nobody could click them (found on 2026-12-24). Tests have to click such a switch, `try off` doesn't notice. `over X Y` says which view a click would reach.
- At `Pose.t` 0 the deck is drawn without perspective, exactly like the picture in Edit. That is why nothing jumps when Try starts.
- In Try the Neo rests at most 48° to the side, but while the mouse holds it, it turns all the way around (`Tilt.drag`). So every side has to be finished. Its shadow is a flat plane that fades out when seen from the side, or it would be a dark line. `tests/new.py` looks whether anything shines through the back.
- Never time the graphics chip with a few frames: when idle it runs slowly, and frames sent together overlap, so each one seems to take as long as all of them. The same picture took 2.5 or 9.9 ms on the same Mac. `Render.time` draws without a break and counts how long the chip was busy (`Render.busy`).
- The shader is compiled when the app starts (`makeLibrary(source:)`): Apple's command line tools have no Metal compiler. A mistake in it shows up in the log as "3D:", not while building.
- Every window we draw in has the color space sRGB (`GlassRoom.init`, `App.showWindow`). Without it macOS converts each picture into the profile of the display when a layer gets it: 4.9 instead of 0.2 ms for the eight keys of one frame, and the colors on the deck depended on the display.
- `Deck.sync` runs with every letter typed in the settings, so `Painter.show` sends pictures only when the page is another one (`tests/apps.txt`). `Painter.again` sends all of them every 20 seconds on purpose: a deck that lost its pictures, for whatever reason, has them back.
- The window and the Neo draw glass through the same `Layout.scene()`. Never draw it separately for one of them.
- Apple's app icons fill 824 of 1024 pixels and have continuous corners of 0.26 of their side (measured, 146 of 637658 pixels differ). `GlassLook.round` 0.52 is the same outline, so an icon and a glass key match exactly. 0.54, the standard before 2.17, is read as 0.52. Draw the shape of a key only with `outline` (app) or `appleRect` (helper).
- The icon of `/Applications/Safari.app` has an arrow, because Safari is a link there. `Apps` follows the link first.
- `Key.original` means something else for a button that opens an app: `false` = no app icon as the key, only small on the glass.
- Without live glass the engine draws the app icons (`look.app`), without the Handoff badge.
- macOS draws every app's icon as Dark, Clear and Tinted itself, also old ones, but only its private IconServices can be asked for it (`Looks`). That may be gone in any new macOS: everything is looked up first, and without it the choice is hidden and buttons show the usual icon. `appearance` 0 is light and 1 dark, `appearanceVariant` 2 tinted and 3 clear (tried out on 27.4).
- macOS hands Clear over on opaque grey, 125 of 255 in every app, with light along the edges. `Looks.glass` takes both away so the rest can lie on our live glass. The numbers for the light are measured.
- An own icon is saved in a key as `icon: "own:ID"`, the icons lie in `my-icons/` in the data folder. The engine only ever gets the drawn file. It is the whole key where the engine draws no face of its own (`custom`), and a small icon on the glass everywhere else. An icon that was deleted shows the button's standard icon.
- How Apple draws an icon is measured with `ictool`, which comes with Icon Composer: every number in the shader of `IconRender` is from there (a canvas of 1024, all in sRGB as saved, light and shadow added and subtracted instead of covering). `LiquidDeck --icon NAME.icon normal|dark|clear|tinted SIDE OUT.png` draws a file for a comparison. Normal icons are off by 2 to 3 of 255 on average, most of it in the outermost pixels. `ictool` must not be part of the app.
- The direction to the edge of a shape has to come from how the distance changes (`slope`). Straight from the nearest pixel of the edge, the light gets tiny hairs.
- The first group and the first layer in a `.icon` file are the ones in front.
- A `Slice` reaches further than you see, and clipping does not stop it from taking clicks. In the editor it once covered the list of layers: `allowsHitTesting(false)`.
- Only the Dock may ask macOS for Handoff (a private entitlement). It shows it as an item with the subrole `AXHandoffDockItem`, which `Apps.ask` reads and presses with the Accessibility permission. Not tried with a real second device yet.
- A simulated deck knows only the Handoff a test names (`handed ID iphone`), or its pictures would depend on the Mac.
- `NSGlassEffectView` only renders fully in an active window. `GlassLayer` doesn't have that problem.
- Photographing our own window needs no Screen Recording permission, but stops while the display sleeps. `GlassRoom.simple()` covers that. Until 2.28.0 an app started while the display slept gave up live glass until its next start. Now the room stays and waits (`misses = 4`). `NEO_BLIND=1` starts a test that way, `blind 0` switches the display on; not tried with a display that really sleeps.
- macOS sometimes keeps bending the old wallpaper after it changed. `SceneInput.below` rebuilds the glass then.
- The pressed key must lie below its neighbours when drops flow together, or it bends their icons.
- Plain commands (feature reports) can be poison for a real Neo (firmware AP2 1.00.017, measured on 2026-12-24): most of them, brightness `3 8`, touch light `3 6`, sleep timer `3 13`, sometimes the logo `3 2`, take exactly 5 seconds and come back as refused, although it seems to obey them. macOS lets only one at a time through (seen in Apple's IOHIDFamily: everything goes through one gate), and until then no picture gets through, not even from another thread. That held up the keys for 10 seconds after a start (2.17.2 to 2.20.0) and up to 18 seconds when dictation turned the lights red. It is a state the Neo gets into: on 2026-12-19 it took them at once, on 2026-12-24 none, not even after restarting the app, and since it was unplugged for five seconds that day it takes them again. What brings it there is unknown (it had been plugged in for two days). `Painter.onStuck` notices it and a hint appears below the brightness slider. So there is no function any more that waits for one: only `ask` and `tell`, which give up after a second. Colors, black and the touch lights go as pictures, which always arrive. `mute on` makes a simulated deck behave like that.
- The same Neo answers questions one late: first comes what was left in its memory, an older answer or our own last command (`3 8 90`). `Painter.seconds` throws the first answer away. After a change it says the old time for a moment, so `stayAwake` looks again for up to two seconds: 2.22.0 to 2.24.0 asked at once and wrote "could not be switched off" although it was off (seen on the real Neo on 2026-12-24, after it was unplugged and took such commands again). Ask with `IOHIDDeviceGetReport`, never with its callback version: macOS copies unused memory into the buffer when the call returns, which is after a fast deck has answered (2.20.1 to 2.21.0 got random numbers and left the sleep timer alone). `./neo nap 60` gives a real deck a sleep timer to try it. It starts the app for that, because Input Monitoring is allowed for the app and not for a terminal.
- macOS takes 0.2 seconds to say how loud it is. An answer that was asked for before someone turned the volume is an old one (`volPoll`): until 2.22.1 it took the change back for a moment, about every fifth time. In the test of the + XL the answer takes 1.1 seconds (`NEO_VOLUME_MS`), so one is always on its way.
- Globals in `main.swift` start in file order.
- Claude's Quick Write listens while a modifier key is held (right ⌘, with right ⌥ to ask). `Kind.held` names the keys, `holdKeys` and `letGo` in `engine.js` say when, and the helper holds them, because it notices when the engine or the app is gone and lets go (`letGoKeys`, at the latest after 125 seconds). A key that stays down makes the whole Mac unusable, so every new way a press can end needs a line in `tests/talk.txt`. `helper-wrap.js` prints `WOULD hold` in tests, nothing is pressed. Events must be `flagsChanged` with the bits for the right side, which is what `CGEvent` makes of these key codes. Claude takes them for real keys (dictating tried on a real Neo on 2026-12-24). The menu offers what the Claude app offers, seen in 19.56994: fn, right ⌘, ⌥, ⌃ or ⇧ alone, right ⌘ with ⌥, right ⌃ with ⇧, or off.
- The app's name must not start with "Claude": such processes count as dictation using the microphone.
- Sign with the same certificate every time, or macOS asks for all permissions again.
- macOS counts an app inside our app as ours: it asks for the microphone in the name of Liquid Deck, and reads the text for it from `app/Info.plist`, not from `engine/miclevel.plist`. While it was missing there (2.0.0 to 2.16.1), macOS stopped the microphone meter at every start and the waveform was only the made-up one (`nextLevel`). Nothing in our logs said so, only the crash reports `miclevel-*.ips`.
- Two copies of the app with the same bundle ID: macOS may start the wrong one. Without the project's certificate, the one `./neo release` makes has another signature than your own build and none of its permissions, so Dictate, hotkeys and the waveform do nothing. That's why only the ZIP stays, and `./neo run` checks which copy started.
- Only one program can own the Neo, and only one can listen on port 47811. Two copies of the app get in each other's way.
- Claude Code only runs a status line in the terminal, not in the Claude desktop app. That is why the optional usage check exists.
- The Neo's touch lights are LED strips. A key picture (96 × 96) sent to index 8 or 9 lights them with a gradient, read from the top of the picture after the usual turn. A thin 96 × 16 picture is accepted but switches them off. One color is a picture of one color: Fill with Color (`0x06`) works too, but it is a plain command, see above.
- Wave Link 3 (tested with 3.5 on a Mac) listens on 127.0.0.1:1884 and up, refuses everyone whose Origin is not `streamdeck://`, and wants `params` to be an object, never null. It is not an official interface. A mute is only shown once Wave Link confirms it: a button must never say muted while the microphone is live. Tests use `tests/wavelink.js`, `tests/safe.js` keeps them away from the real one.
- What the real Wave Link 3 does differently from the notes on the net (seen on 2026-12-24): sound levels come only for a channel asked for by its own id (`"id": "all"` is accepted and silent), about 20 times a second, from 0 to 1 and already smooth. `focusedAppChanged` comes once right after subscribing, without `channel` if the app has none. An app is only ever in one channel: `addToChannel` takes it out of the old one, which stays there empty. There is no call that takes an app out again. App ids are bundle ids.
- The sound levels cost 7 % of a core in the app and 3 % in the helper on an M5 while something plays (simulated +, three dials and a button), less in low power, nothing in silence. The green in the bars is a layer of its own (`StripLayer.bars`): only it moves 20 times a second, texts and icons are drawn again only when they change. That was 21 % before. `conf.dark` stops them while nobody sees the deck.
- A dial for Wave Link is saved as `wave:` and the channel's id, with the name beside it. `Knob.of` knows the prefix, `Knob.standard` is what a page without own dials gets.
- Spotify renews its login with a new token each time, so two programs can't share one.
- `lead()` in `engine.js` says whose song the Infobar and the dial show. Music and Cider are only asked if their button is on the page, or if switched on under Connections and there is an Infobar with songs or the song dial. Never ask Music without that: macOS shows everyone a question the first time.
- Cider (from its documentation and tests with `tests/cider.js`, not tried with the real app): port 10767, header `apptoken`, 401 or 403 means it wants a token. The token lies in `cider-token.json` (only the user can read it, not in backups). Never log `e.message` of a `fetch` with it: a refused header repeats its value.
- `tests/songs.js` plays Spotify and Music for tests (`NEO_PLAYERS=spotify:play,music:closed`), and answers for the servers covers come from. In a test `songs music on` flips the switch, `token X` sets the one for Cider, `players` prints both states.
- Plugins from Elgato's Marketplace are encrypted (the manifest starts with `ELGATO`). Never try to open them: we only say so. Open plugins work.
- An icon pack is `manifest.json` (Name, Author, Icon, License, a path to a text file; Elgato's docs also spell it Licence), `icons.json` (path inside `icons/`, name, tags) and `icons/` with SVG, PNG, JPG, GIF or WEBP (Elgato's documentation and an open pack on GitHub, 2026-12-25). Whether Elgato encrypts icon packs from its Marketplace like its plugins is unknown, no real one was at hand: what starts with `ELGATO` or can't be read is only named, with a lock. Never copy or unpack from Elgato's folder. A chosen icon goes through `Pictures`, so removing a pack changes no button. Its names stay out of the log, also in errors: only the number of an error.
- Tests never look into Elgato's real folder: `Packs.elgato` is `NEO_ICON_PACKS` there. `icons! 5 NAME WORDS` takes a picture of the icon picker of key 5 with a search, `pack` does the rest (`tests/packs.py` makes the packs).
- With scroll bars that are always shown, a grid with fixed columns as wide as the panel sticks out to the left. Use flexible ones.
- A plugin key's face is a normal custom key for the engine: the plugin's picture goes through `Pictures` (folder `plugin-images/`, tidied) and lands in `look`. Plugins never talk to the engine.
- Test windows stay outside the screen (`AwakeWindow.hideAway`), all but the clear tip of one corner: without it macOS stops the display link and nothing moves. `NEO_SHOW=1` shows them. Never start `./neo try` while `./neo test` runs.
- Sidecar has only a private interface (`SidecarDisplayManager`, looked up at runtime on 27.4, no special right needed to ask it for devices). Connecting was written after the names of its functions and never tried with an iPad. Its errors can name the iPad, so only their number goes into the log.
- A window grows only to what fits the display it is on: `Screens.shift` makes it smaller first, moves it, then sets the size again.
- A bar that fills a field of the strip lies under its text. While the field rests, `StripLayer.bars` draws all of it (`under`), so the sound level doesn't redraw the text 20 times a second. Text that moves does redraw it, 15 times a second: 13 % of a core on an M5.
- A simulated deck must never open anything on the Mac it runs on: the tests once brought Safari and Mail to the front with every run. Open apps, pages and files only through `Outside` (`Actions.swift`), which prints `WOULD open …` on a simulated deck.
- `tests/elgato.txt` and `tests/motion.txt` run after the other tests, not beside them: they slow down the others' timing checks.
- A moving wallpaper is never cut into files per frame: `Walls.pieces` cuts each frame in memory, `GlassRoom` puts the pieces under the glass and photographs every key anew. Frames stop while the Mac sleeps, the display is off (no photo comes back), nobody used the Mac or the deck for 5 minutes, or neither a deck nor the window is there.
