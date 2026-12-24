# Liquid Deck

Liquid Glass for the Elgato Stream Deck Neo and XL, with beta support for the Stream Deck +, + XL, Classic and Mini. A Mac app that talks to the Stream Deck directly, so Elgato's app is not needed.

![A black Stream Deck Neo running Liquid Deck](docs/neo-black.jpg)

<sub>Rendered image. The glass on the keys is drawn by Liquid Deck, at a higher resolution than the real display.</sub>

- **Real Liquid Glass on the keys.** Every button bends the wallpaper behind it, swells when you press it, and can be adjusted: frost, depth, edges, light, color.
- **Try before you plug in.** Add any supported model, set it up and press its buttons right in the window, even without owning it. Every model is there in 3D: turn it with the mouse, its keys go down and its dials turn.
- **Dials and touch strip.** On the + models every dial has its own piece of glass on the strip. Turn it and the glass grows into a big slider: volume, Spotify, focus timer, pages, brightness, and the channels of Elgato Wave Link.
- **Drag and drop.** Pull buttons and Infobars from the library onto the Neo. Everything saves by itself and can be undone.
- **Your own buttons.** Open apps and websites, run Apple Shortcuts, press hotkeys, type text, or do several things in a row. Each with its own icon, color and name, and different actions for press, hold and double press. A button that opens an app is the app's real icon, or a symbol on glass if you prefer. Under Style the icon can also be Dark, Clear or Tinted in any color, as on the home screen of an iPhone.
- **Your own icons.** Build them from layers of Liquid Glass, like in Apple's Icon Composer: symbols, text, emoji, shapes and pictures, on live glass or as a proper app icon.
- **Wallpapers.** Use the built-in ones or your own photos. A set of four can follow the sun through dawn, day, dusk and night.
- **Screensavers.** A big clock of glass, floating drops, silk, or your own picture or video, across the whole deck while nobody uses it. The glass, colors and speed can be adjusted.
- **Volume, music, timer.** A volume slider across two keys, Spotify with album covers, a focus timer.
- **Claude, if you use it.** Dictation, also into any other app, new chat, your usage limits, and a note when Claude Code is done.

![Close-up of the glass on the keys](docs/neo-black-close.jpg)

<sub>Rendered image</sub>

![The Liquid Deck window, and the Neo in front of it with the same page](docs/window.jpg)

<sub>The real window in a rendered scene. What you arrange here is on the Neo at once.</sub>

![The Neo tipped back in Try mode](docs/try.jpg)

<sub>Click Try and the Stream Deck tips back. Its keys go down when you click them, or press them on the real one.</sub>

![A Stream Deck + while its volume is being turned](docs/plus.jpg)

![All six models running Liquid Deck: the +, the + XL and the XL behind the Classic, the Neo and the Mini](docs/all.jpg)

<sub>Rendered image, all six at their real size to each other: the +, + XL and XL, in front of them the Classic, Neo and Mini.</sub>

## What you need

- A Stream Deck Neo or XL. I build and test on a Neo, and an owner of an XL reports that everything works there. The +, + XL, Classic (MK.2, 2019), Mini and the Modules with 6, 15 and 32 keys are in beta: tested only on simulated ones, so please report how it goes. The first Stream Deck, the Studio and the Pedal don't work
- macOS 26 or newer
- For the download, a Mac with Apple silicon (M1 or newer). On an Intel Mac, build it yourself

## Install

1. Download the newest `Liquid-Deck` ZIP from the [releases page](https://github.com/antonzprl/liquid-deck/releases), open it and drag **Liquid Deck** into your Applications folder.
2. Open it. macOS says it can't check the app, because it isn't notarized by Apple (that needs a paid developer account). Close that message.
3. Open **System Settings > Privacy & Security**, scroll down and click **Open Anyway** next to Liquid Deck. This is needed only for the first download.
4. Allow **Input Monitoring** when asked, then quit and reopen Liquid Deck.

If you'd rather not open an app macOS can't check, build it yourself.

### Updates

**Check for Updates…** is in the menu bar and in the settings. If you allow it, Liquid Deck also asks GitHub once a day. Nothing about you or your Mac is sent, and nothing is installed before you click **Update**. In the settings you choose whether you want to hear about full releases only, or about betas too.

Your pages and settings are not part of the app, so an update doesn't touch them. A copy of them is made first, in `backups` in the data folder (the last two are kept). An update is installed only if it is signed by this project, and if a new version doesn't start, the old one comes back with your pages and settings as they were.

Coming from 2.15.1 or older? Those versions can't update themselves: download the new one once by hand and replace the old app. To macOS it is a new app this one time, so remove Liquid Deck from Input Monitoring and Accessibility in System Settings with the minus button, open it again and allow both.

### Build it yourself

You need Node.js 22 or newer, from [nodejs.org](https://nodejs.org) or with `brew install node`, and Apple's command line tools: `xcode-select --install`.

```bash
git clone https://github.com/antonzprl/liquid-deck.git
cd liquid-deck
./neo run
```

This builds the app on your Mac (about a minute, the first time) and starts it. After that, open it like any other app from `build/Liquid Deck.app`. You can move it to Applications.

### Permissions

macOS asks for two permissions:

| Permission | Why |
| --- | --- |
| Input Monitoring | To read the Neo's keys. Nothing works without it. Quit and reopen Liquid Deck after allowing it. |
| Accessibility | For media keys, hotkeys, typed text and dictation |

It also asks before it controls Spotify or Shortcuts for the first time, for Bluetooth to show when headphones or a speaker connect, and for the microphone only if you use a button for dictation.

Quit Elgato's app if it runs. Liquid Deck steps aside while it is open, because only one program can use the Neo.

## Settings

Click the gear at the top of the window, or press ⌘,.

**Performance.** Low Power is for Macs that struggle with the 3D view and moving wallpapers. The glass on the keys stays, but moving wallpapers hold still, the Stream Deck in Try is drawn more simply, and animations are less smooth. **Automatic** switches it on while your Mac is in Low Power Mode, gets hot or can't keep up, and if you like, whenever it runs on battery. You can also always use Full or Low Power, or switch off the 3D view.

**Screensaver.** When nobody uses the Mac or the Stream Deck for a while, the whole deck becomes one picture. **Clock** shows the time in big digits of glass, **Drops** lets drops of glass float over your wallpaper and flow together, **Silk** moves colored cloth. You can also add your own picture, animated GIF or video: it fills the whole deck, and a video plays without sound, over and over (the first 10 minutes of it). They run across every key, the Infobar or touch strip and the touch lights. The first press only brings your buttons back. Choose one behind the gear and press Start Now to see it. It is off until you do. **Adjust** below it changes how it looks, also while it runs: the bending, frost, edge light, rainbow edge and tint of the glass and how dark the wallpaper gets, the thickness of the digits and the date, the number, size and speed of the drops, and the colors, folds and light of the silk.

**Turn Off When Away.** The keys go dark after 5 minutes to 2 hours without anyone using the Mac or the Stream Deck. The first press turns them back on and does nothing else. They stay on while the focus timer runs. A Stream Deck also has a sleep timer of its own, which Elgato's app sets. Liquid Deck switches it off while it runs, so only this setting counts.

## Connections

Click **Connections** at the top of the window. Everything there is optional and off at first. Buttons that need one say "Set Up" until it is done.

**Spotify.** Covers, play and skip work with the Spotify app on your Mac, without logging in. To also control music playing on your phone or a speaker, you need Spotify Premium and your own free Spotify app, because Spotify limits how many people can share one:

1. Open the [Spotify developer dashboard](https://developer.spotify.com/dashboard), create an app and tick Web API.
2. Add `http://127.0.0.1:47812/callback` as its Redirect URI.
3. Paste the Client ID into Liquid Deck and click Log In.

**Claude usage.** Shows your 5-hour and weekly limits. Liquid Deck never sees your Claude login: Claude Code passes these numbers to a [status line script](https://code.claude.com/docs/en/statusline), and Liquid Deck reads them from there. They update while you use Claude Code in the terminal. If you already have a status line, it stays.

The Claude desktop app doesn't run status lines. For it, you can switch on **Also Check for the Desktop App**. **This uses a little of your limit:** Liquid Deck then sends a one-word message to Haiku through Claude Code and reads the limits from the reply. That is about 600 tokens per check, at most every 10 minutes, and only while you use the Claude app or Claude Code is working. A long task that Claude Code does on its own counts too, so it can check while you are away. Normal chats count too, because the limits are for your whole account. To know when, Liquid Deck looks at whether the Claude app is in front and when you last typed or clicked, never at what. It is off by default.

**Claude Code messages.** The Infobar tells you when Claude Code finished or needs you, through [hooks](https://code.claude.com/docs/en/hooks).

Both Claude switches add an entry to `~/.claude/settings.json` and remove it again when switched off. The file as it was before is kept next to it.

**Wave Link.** Dials for the volume of [Elgato Wave Link](https://www.elgato.com/us/en/s/wave-link-app) 3 channels on the + models, and buttons that mute a channel on every model. A muted channel stays muted when you turn its dial. Green in the bar shows how loud a channel is right now, on buttons the waves of the speaker do. The channel of the app in front is lit, and an **App to Channel** button puts that app into the channel you chose. Elgato offers this connection only to its own Stream Deck app, so an update of Wave Link can break it. Everything stays on your Mac.

**Light.** Make a Shortcut that switches your light in Apple's Shortcuts app, and choose it in the Light button's settings. A second Shortcut that returns On or Off is optional.

**Dictation.** Set a keyboard shortcut for dictation in the Claude app, then record the same one in the Dictate button's settings.

**Dictation in any app.** Switch on Dictate anywhere in the Claude app (Settings, Desktop app). Then hold **Dictate Anywhere** and speak: Claude types your words where the cursor is. Hold **Ask Anywhere** and say what Claude should write or change. The buttons hold down Claude's own keys, right ⌘ and right ⌘ with right ⌥. If you chose others in Claude, choose the same ones in the button's settings. The button shakes if Claude didn't listen. Switch on **Insert Right Away** in Ask Anywhere's settings and Claude's text goes in without a preview. This needs the Claude app in English.

## Wallpapers

Add a photo in the page settings, or select "Follows the Sun", click "Use My Own Pictures…" and choose one for each time of day. Sunrise is calculated for your time zone's main city. For exact times, enter your latitude and longitude.

## Your own icons

Click a button, then **Make Your Own Icon…**. Add symbols, text, emoji, shapes, pictures or the icon of an app as layers. Drag them in the big icon to move them, pull a corner to change their size, and drag them in the list to change what is in front. Every layer can be glass, with its own light edge, translucency, blur and shadow. Layers in a group become one piece of glass.

- **Background.** Liquid Glass shows the wallpaper through the icon, like every other button. A color or a gradient makes it look like an app on the home screen.
- **Style.** Default, Dark, Clear and Tinted are four looks of the same icon. In Dark you can give layers other colors.
- **Icon Composer.** **Import…** opens `.icon` files made with Apple's Icon Composer, and **Export…** writes them, or a picture. A few settings of Icon Composer that Liquid Deck doesn't have are left out, such as separate values for each look other than colors for Dark.

Your icons are kept in one list, so you can use the same one on several buttons. When you change it, all of them change.

## Coming from Elgato's app

**Your buttons.** Choose **Import Elgato Profile…** in the menu bar or below the page settings, then pick an exported `.streamDeckProfile`, a Stream Deck backup, or a profile in `~/Library/Application Support/com.elgato.StreamDeck/ProfilesV3`. Its pages are added to yours. Elgato's own actions become Liquid Deck's: Website, Open, Hotkey, Text, Multimedia, Multi Action, press/double/hold logic, folders (as pages with a way back) and page switching. Titles keep their place and colour, and pictures come along. What the dials of a Stream Deck + did can't be imported yet. It is listed after the import, like buttons that don't fit on your model and Elgato features Liquid Deck doesn't have.

**Pictures on glass.** A picture with a plain background, which most Elgato icons have, loses the background so its symbol sits on the glass. Choose **Fill the Key** under Picture to show it as it is. Your own pictures work the same way: **Picture…** next to Icon.

**Plugins.** Liquid Deck runs plugins made for Elgato's app, with their own settings page. Choose **Install Elgato Plugin…** and pick a `.streamDeckPlugin` file or an `.sdPlugin` folder. They appear under Plugins in the button library. Imported buttons of a plugin start working once it is installed. Some limits:

- A plugin is a program that runs with your rights. Only install plugins you trust.
- Plugins from **Elgato's Marketplace are encrypted** so that only Elgato's app can run them. Liquid Deck tells you when it finds one. Many plugins are also published openly, for example on GitHub, and those work.
- Plugins for the dials of the Stream Deck +, plugins made as a web page, and switching to profiles a plugin brings along are not supported yet.

## Your data

Everything stays on your Mac, in `~/Library/Application Support/Liquid Deck`. There is no tracking and no server. The app itself only connects to Spotify (album covers, and the login if you use it) and to GitHub when it looks for an update. The optional usage check goes through Claude Code. A button that sends a web request goes where you told it to. A problem report opens in your browser, and only you can send it. Plugins you install are programs of their own and connect wherever their makers chose.

## Remove it

Switch off both Claude connections, quit Liquid Deck, then delete the app and the folder above.

## If something doesn't work

- **The Stream Deck stays dark:** check Input Monitoring in System Settings, and that Elgato's app is closed. The top of the window says what is wrong.
- **The brightness doesn't change:** unplug the Stream Deck for a few seconds and plug it in again. A Neo can get into a state in which it shows its buttons but refuses such commands.
- **The buttons stopped reacting after an update from 2.15.1 or older:** to macOS, those versions were a different app. Remove Liquid Deck from Input Monitoring and Accessibility in System Settings with the minus button, open it again and allow both.
- **macOS asks for permissions after every build:** without an Apple developer certificate, every build looks like a new app to macOS. A free Apple account is enough: add it in Xcode under Settings, Accounts, and create an "Apple Development" certificate.
- **The glass looks simpler after a macOS update:** the live glass uses parts of macOS that Apple does not document. If they change, Liquid Deck falls back to calculated glass.
- **Anything else:** see below.

## Report a problem

Choose **Report a Problem…** in the menu bar, in the Help menu or in the settings, and describe what happened. Liquid Deck adds the versions of the app and macOS, your Mac's and Stream Deck's model, which permissions and connections are on, the newest lines of its log, and what macOS noted if a part of it crashed. If you like, also which kinds of buttons are on the page and a picture of the window.

You see the exact text first. Then your browser opens it as a new issue on GitHub, and nothing is sent until you create the issue there. **Issues are public**, and you need a free GitHub account. Names, folders, addresses and logins are taken out of the log, but have a look before you send it. A longer version is saved as a file on your Mac, in case you want to add it.

After a crash, Liquid Deck asks once whether you want to report it. You can switch that off in the settings.

## Changing it

`./neo` lists all commands. `./neo test` runs everything on a simulated Neo, so you don't need the hardware. [CLAUDE.md](CLAUDE.md) explains how the parts fit together.

This is a hobby project. Bug reports and pull requests are welcome, but may go unanswered.

## Licence

[MIT](LICENSE). Liquid Deck is not affiliated with or endorsed by Elgato, Apple, Anthropic or Spotify. Their names and marks belong to them.
