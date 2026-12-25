[← Liquid Deck](../README.md)

# Help

## Learn it

- **Tutorial:** choose **Tutorial** in the Help menu. In about three minutes it shows you everything important in the real window. You try it on a practice page, your own pages stay as they are.
- **Help page:** choose **Liquid Deck Help** in the Help menu (⌘?). Search for a word, and most answers take you straight to the right setting.

## If something doesn't work

- **The Stream Deck stays dark:** check Input Monitoring in System Settings, and that Elgato's app is closed. The top of the window says what is wrong.
- **The brightness doesn't change:** unplug the Stream Deck for a few seconds and plug it in again. A Neo can get into a state in which it shows its buttons but refuses such commands.
- **The buttons stopped reacting after an update from 2.15.1 or older:** to macOS, those versions were a different app. Remove Liquid Deck from Input Monitoring and Accessibility in System Settings with the minus button, open it again and allow both.
- **macOS asks for permissions after every build:** without an Apple developer certificate, every build looks like a new app to macOS. A free Apple account is enough: add it in Xcode under Settings, Accounts, and create an "Apple Development" certificate.
- **The glass looks simpler after a macOS update:** the live glass uses parts of macOS that Apple does not document. If they change, Liquid Deck falls back to calculated glass.
- **Anything else:** report it, see below.

## Report a problem

Choose **Report a Problem…** in the menu bar, in the Help menu or in the settings, and describe what happened. Liquid Deck adds the versions of the app and macOS, your Mac's and Stream Deck's model, which permissions and connections are on, the newest lines of its log, and what macOS noted if a part of it crashed. If you like, also which kinds of buttons are on the page and a picture of the window.

You see the exact text first. Then your browser opens it as a new issue on GitHub, and nothing is sent until you create the issue there. **Issues are public**, and you need a free GitHub account. Names, folders, addresses and logins are taken out of the log, but have a look before you send it. A longer version is saved as a file on your Mac, in case you want to add it.

After a crash, Liquid Deck asks once whether you want to report it. You can switch that off in the settings.

## Updates

**Check for Updates…** is in the menu bar and in the settings. If you allow it, Liquid Deck also asks GitHub once a day. Nothing about you or your Mac is sent, and nothing is installed before you click **Update**, unless you turn on **Install Automatically**. In the settings you choose whether you want to hear about full releases only, or about betas too.

**Install Automatically** is off at first. When it is on, a new version is installed two days after your Mac found it, once nobody has used the Mac or the Stream Deck for 5 minutes, the window is closed, and neither the focus timer nor dictation is running. The Stream Deck is off for a few seconds. Afterwards the window tells you what is new. A version that was taken back in the meantime is not installed, and one that didn't start is not tried again. Nothing is downloaded over a phone's hotspot or in Low Data Mode.

Your pages and settings are not part of the app, so an update doesn't touch them. A copy of them is made first, in `backups` in the data folder (the last two are kept). An update is installed only if it is signed by this project, and if a new version doesn't start, the old one comes back with your pages and settings as they were.

Coming from 2.15.1 or older? Those versions can't update themselves: download the new one once by hand and replace the old app. To macOS it is a new app this one time, so remove Liquid Deck from Input Monitoring and Accessibility in System Settings with the minus button, open it again and allow both.

## Remove it

Switch off both Claude connections, quit Liquid Deck, then delete the app and the folder above.
