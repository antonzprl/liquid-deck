<h1>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/logo/logo-dark.png">
    <img src="docs/logo/logo-light.png" alt="Liquid Deck" height="80">
  </picture>
</h1>

**Live Liquid Glass for your Elgato Stream Deck.** A free Mac app that talks to the Stream Deck directly, so you don't need Elgato's.

[![Download for Mac](docs/download.svg)](https://github.com/antonzprl/liquid-deck/releases/latest/download/Liquid-Deck.zip)&nbsp; [![Support on Ko-fi](docs/coffee.svg)](https://ko-fi.com/antonz)

<sub>Free and open source · macOS 26 or newer · Apple silicon · [What's new](https://github.com/antonzprl/liquid-deck/releases/latest) · [How to open it the first time](#install)</sub>

![Liquid Deck in motion: keys swell when pressed, the volume rises, the Stream Deck Neo tips back in 3D and changes its page, then a dial of a Stream Deck + is turned](docs/demo.webp)

<sub>Filmed in the app. The 3D view works without a Stream Deck too.</sub>

- **Real Liquid Glass on the keys.** Every button bends the wallpaper behind it and swells when you press it. Frost, depth, edges, light and color can be adjusted.
- **Try before you plug in.** Every model is there in 3D. Turn it with the mouse, press its keys, turn its dials, even without owning one.
- **Easy to set up.** Click the + on a key and choose a button or an app, or drop one from the Finder. Start with ready-made pages for music, work or streaming, and learn the rest in a three-minute tutorial.
- **Your own buttons.** Open apps and websites, run Shortcuts, press hotkeys, type text, or do several things in a row, with different actions for press, hold and double press. With real app icons, or [icons you build from layers of glass](docs/looks.md#your-own-icons).
- **Volume, music, timer.** A volume slider across two keys, Spotify, Apple Music and Cider with album covers, a focus timer. On the + models, dials with glass that grows into a big slider.
- **[Themes, wallpapers and screensavers](docs/looks.md).** One click gives a page a complete look. Or one picture across all keys: your own photo or video, a sunset that moves, or a set that follows the sun. A big glass clock, floating drops, falling petals or your own video while you're away.
- **[Bring your setup](docs/elgato.md).** Import profiles from Elgato's app, and run plugins that aren't encrypted by Elgato's Marketplace.
- **[Claude, if you use it](docs/connections.md).** Dictate into any app, see your usage limits, and get a note when Claude Code is done. A small axolotl on a button shows what it is doing.
- **Private.** No tracking, no account needed, no server. Everything stays on your Mac.

![A black Stream Deck Neo running Liquid Deck](docs/neo-black.jpg)

![The Liquid Deck window, and the Neo in front of it with the same page](docs/window.jpg)

![All six models running Liquid Deck: the +, the + XL and the XL behind the Classic, the Neo and the Mini](docs/all.jpg)

<sub>Rendered images. The glass on the keys is drawn by Liquid Deck, at a higher resolution than the real display, and the window is the real one.</sub>

## Which Stream Decks work

| Model | |
| --- | --- |
| **Neo** | Works. I build and test on one |
| **XL** | Works, says an owner |
| **+, + XL, Classic (MK.2, 2019), Mini, Modules with 6, 15 and 32 keys** | Beta: only tested on simulated ones. If you own one, please [tell me how it goes](https://github.com/antonzprl/liquid-deck/issues) |
| The first Stream Deck, Studio, Pedal | Don't work |

You need macOS 26 or newer, and for the download a Mac with Apple silicon (M1 or newer). On an Intel Mac, [build it yourself](#build-it-yourself).

## Install

1. [Download Liquid Deck](https://github.com/antonzprl/liquid-deck/releases/latest/download/Liquid-Deck.zip), open the ZIP and drag **Liquid Deck** into your Applications folder.
2. Open it. macOS says it can't check the app, because it isn't notarized by Apple (that needs a paid developer account). Close that message.
3. Open **System Settings > Privacy & Security**, scroll down and click **Open Anyway** next to Liquid Deck. This is needed only for the first download.
4. Allow **Input Monitoring** when asked, then quit and reopen Liquid Deck.

If you'd rather not open an app macOS can't check, [build it yourself](#build-it-yourself).

From then on, Liquid Deck [updates itself](docs/help.md#updates) when you click Update, or automatically if you turn that on. Coming from 2.15.1 or older? [Read this first](docs/help.md#updates).

### Permissions

macOS asks for two permissions:

| Permission | Why |
| --- | --- |
| Input Monitoring | To read the Neo's keys. Nothing works without it. Quit and reopen Liquid Deck after allowing it. |
| Accessibility | For media keys, hotkeys, typed text and dictation |

It also asks before it controls Spotify, Music or Shortcuts for the first time, for Bluetooth to show when headphones or a speaker connect, and for the microphone only if you use a button for dictation.

Quit Elgato's app if it runs. Liquid Deck steps aside while it is open, because only one program can use the Neo.

### Build it yourself

You need Node.js 22 or newer, from [nodejs.org](https://nodejs.org) or with `brew install node`, and Apple's command line tools: `xcode-select --install`.

```bash
git clone https://github.com/antonzprl/liquid-deck.git
cd liquid-deck
./neo run
```

This builds the app on your Mac (about a minute, the first time) and starts it. After that, open it like any other app from `build/Liquid Deck.app`. You can move it to Applications.

## More

- [Connections](docs/connections.md): Spotify, Apple Music, Cider, Claude, Wave Link, your light, dictation
- [Buttons, wallpapers, icons and settings](docs/looks.md)
- [Coming from Elgato's app](docs/elgato.md): profiles, pictures, plugins
- [Help](docs/help.md): if something doesn't work, reporting a problem, updates, removing it

## Your data

Everything stays on your Mac, in `~/Library/Application Support/Liquid Deck`. There is no tracking and no server. The app itself only connects to Spotify (album covers, and the login if you use it), to Apple for the album covers of Cider if you use its button, and to GitHub when it looks for an update. The optional usage check goes through Claude Code. A button that sends a web request goes where you told it to. A problem report opens in your browser, and only you can send it. Plugins you install are programs of their own and connect wherever their makers chose.

## Changing it

`./neo` lists all commands. `./neo test` runs everything on a simulated Neo, so you don't need the hardware. [CLAUDE.md](CLAUDE.md) explains how the parts fit together.

This is a hobby project. Bug reports and pull requests are welcome, but may go unanswered.

Liquid Deck is free. If you like it, you can [buy me a coffee](https://ko-fi.com/antonz).

## Licence

[MIT](LICENSE). Liquid Deck is not affiliated with or endorsed by Elgato, Apple, Anthropic or Spotify. Their names and marks belong to them.
