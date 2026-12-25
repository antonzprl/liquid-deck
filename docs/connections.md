[← Liquid Deck](../README.md)

# Connections

Click the gear at the top of the window, then **Connections**. Everything there is optional and off at first. Buttons that need one are marked with an orange exclamation mark until it is done, and say what is missing.

**Spotify.** Covers, play and skip work with the Spotify app on your Mac, without logging in. To also control music playing on your phone or a speaker, you need Spotify Premium and your own free Spotify app, because Spotify limits how many people can share one:

1. Open the [Spotify developer dashboard](https://developer.spotify.com/dashboard), create an app and tick Web API.
2. Add `http://127.0.0.1:47812/callback` as its Redirect URI.
3. Paste the Client ID into Liquid Deck and click Log In.

**Apple Music and Cider.** Both have a button of their own, which shows the cover, plays or pauses with a press and skips when you hold it. Neither needs a login. If the app is closed, a press opens it.

- **Apple Music:** macOS asks once if Liquid Deck may control Music. Some songs you stream have no cover that other apps can read, then the button shows a symbol.
- **[Cider](https://cider.sh):** Liquid Deck talks to Cider on this Mac. If the button says Token, make one in Cider's settings under Connectivity, Manage External Application Access, and paste it under Connections. It is kept in a file only you can read and never gets into a backup, a log or a report. Covers come from Apple's servers.

To see their songs on the Infobar and the song dial of the + models too, switch that on for each app under Connections. On a page with one of their buttons this works without the switch. If several apps play, Spotify comes first, and the dial controls the app whose song it shows. While you dictate, the one that plays gets quieter, like Spotify does.

**Claude usage.** Shows your 5-hour and weekly limits. Liquid Deck never sees your Claude login: Claude Code passes these numbers to a [status line script](https://code.claude.com/docs/en/statusline), and Liquid Deck reads them from there. They update while you use Claude Code in the terminal. If you already have a status line, it stays.

The Claude desktop app doesn't run status lines. For it, you can switch on **Also Check for the Desktop App**. **This uses a little of your limit:** Liquid Deck then sends a one-word message to Haiku through Claude Code and reads the limits from the reply. That is about 600 tokens per check, at most every 10 minutes, and only while you use the Claude app or Claude Code is working. A long task that Claude Code does on its own counts too, so it can check while you are away. Normal chats count too, because the limits are for your whole account. To know when, Liquid Deck looks at whether the Claude app is in front and when you last typed or clicked, never at what. It is off by default.

**Claude Code messages.** The Infobar tells you when Claude Code finished or needs you, through [hooks](https://code.claude.com/docs/en/hooks).

**Axolotl.** A small axolotl on a button shows what Claude Code is doing: thinking, reading, testing, waiting for you or done. While Claude Code rests, it does something of its own now and then, or climbs out and visits your other buttons. It never presses one. Hold its button to let it out, and hold it again to call it back. If you want it to stay where it is, switch on **Stay in Its Key** in the settings of its button. It only hears the kind of work, never commands, files or messages. Without the switch it just lives its own life.

All three Claude switches add an entry to `~/.claude/settings.json` and remove it again when switched off. The file as it was before is kept next to it.

**Wave Link.** Dials for the volume of [Elgato Wave Link](https://www.elgato.com/us/en/s/wave-link-app) 3 channels on the + models, and buttons that mute a channel on every model. A muted channel stays muted when you turn its dial. Green in the bar shows how loud a channel is right now, on buttons the waves of the speaker do. The channel of the app in front is lit, and an **App to Channel** button adds that app to the channel you chose. Its button shows the name of the channel, unless you switch off **Show on the Button**. Elgato offers this connection only to its own Stream Deck app, so an update of Wave Link can break it. Everything stays on your Mac.

**Light.** Make a Shortcut that switches your light in Apple's Shortcuts app, and choose it in the Light button's settings. A second Shortcut that returns On or Off is optional.

**Dictation.** Set a keyboard shortcut for dictation in the Claude app, then record the same one in the Dictate button's settings.

**Dictation in any app.** Switch on Dictate anywhere in the Claude app (Settings, Desktop app). Then hold **Dictate Anywhere** and speak: Claude types your words where the cursor is. Hold **Ask Anywhere** and say what Claude should write or change. The buttons hold down Claude's own keys, right ⌘ and right ⌘ with right ⌥. If you chose others in Claude, choose the same ones in the button's settings. The button shakes if Claude didn't listen. Switch on **Insert Right Away** in Ask Anywhere's settings and Claude's text goes in without a preview. This needs the Claude app in English.
