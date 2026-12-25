[← Liquid Deck](../README.md)

# Coming from Elgato's app

**Your buttons.** Choose **Import Elgato Profile…** in the menu bar or below the page settings, then pick an exported `.streamDeckProfile`, a Stream Deck backup, or a profile in `~/Library/Application Support/com.elgato.StreamDeck/ProfilesV3`. Its pages are added to yours. Elgato's own actions become Liquid Deck's: Website, Open, Hotkey, Text, Multimedia, Multi Action, press/double/hold logic, folders (as pages with a way back) and page switching. Titles keep their place and colour, and pictures come along. What the dials of a Stream Deck + did can't be imported yet. It is listed after the import, like buttons that don't fit on your model and Elgato features Liquid Deck doesn't have.

**Pictures on glass.** A picture with a plain background, which most Elgato icons have, loses the background so its symbol sits on the glass. Choose **Fill the Key** under Picture to show it as it is. Your own pictures work the same way: **Picture…** next to Icon.

**Icon packs.** Click a button, then **All…** next to Icon. Next to Apple's symbols you find the icon packs Elgato's app has on this Mac, also those it installed from the Marketplace. Search them by name or tag. **Add Pack…** takes a `.streamDeckIconPack` file or an `.sdIconPack` folder you downloaded, or drop it on the window. An icon you choose is copied and lies on the glass like your own pictures, or turn on **Fill the Key**. Some details:

- Liquid Deck only reads the packs in Elgato's folder and never changes them. Packs you added yourself can be removed again, buttons keep their icons.
- **License** shows the terms the author put into the pack.
- If a pack is encrypted for Elgato's app, you only see its name with a lock.
- Animated icons are shown as a still picture.
- An icon can be an SVG, PNG, JPG, GIF or WEBP file of up to 20 MB, a pack up to 300 MB.

**Plugins.** Liquid Deck runs plugins made for Elgato's app, with their own settings page. Choose **Install Elgato Plugin…** and pick a `.streamDeckPlugin` file or an `.sdPlugin` folder. They appear under Plugins in the button library. Imported buttons of a plugin start working once it is installed. Some limits:

- A plugin is a program that runs with your rights. Only install plugins you trust.
- Plugins from **Elgato's Marketplace are encrypted** so that only Elgato's app can run them. Liquid Deck tells you when it finds one. Many plugins are also published openly, for example on GitHub, and those work.
- Plugins for the dials of the Stream Deck +, plugins made as a web page, and switching to profiles a plugin brings along are not supported yet.
