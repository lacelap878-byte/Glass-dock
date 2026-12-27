# GlassDock

A floating glass dock and full-screen app grid for Windows 11. It replaces the taskbar with something closer to macOS and Linux, and keeps the shortcuts you already know.

![The dock in its two main glass styles](docs/preview.png)

*Drawn preview, not a screenshot. The app icons are made up.*

## What it does

- **Floating dock** that hides itself, with icons that grow as you hover
- **Live glass** in four styles: clear, frosted light, frosted dark and liquid. It follows whatever is behind the dock
- **App grid** on the Windows key, with search, pages and a blurred background
- **Easy pinning:** click **+** and tick the apps you want, or drag a shortcut, program, folder or file onto the dock
- **Status icons:** Wi-Fi, Bluetooth, volume, battery, time, tray icons, show desktop
- **Spotify controls** while Spotify is open
- **Win+X style menu,** power buttons, running scripts and USB eject
- **Sticky note** that lists the shortcuts

## You need

- Windows 11
- [Rainmeter](https://www.rainmeter.net) 4.5 or newer
- [AutoHotkey](https://www.autohotkey.com) **v2** (64-bit)

## Install

1. Install Rainmeter and AutoHotkey v2.
2. Copy the inner `GlassDock` folder (the one with `GlassDock.ini` in it) to `Documents\Rainmeter\Skins\`. Keep the name `GlassDock`.
3. In Windows Settings, go to **Personalisation > Taskbar > Taskbar behaviours** and turn on **Automatically hide the taskbar**.
4. Right-click the Rainmeter tray icon, choose **Refresh all**, then load **GlassDock > GlassDock.ini**.
5. Move the mouse to the bottom middle of the screen.

The first start copies the apps pinned to your taskbar onto the dock. Rainmeter closes and reopens once, so that it draws at full resolution. It starts with Windows as long as Rainmeter does.

To see the sticky note, press **Ctrl+Alt+N**.

## What it changes on your PC

- It hides the Windows taskbar while it runs. **Ctrl+Alt+B** brings it back at any time.
- It takes over the Windows key, Win+X, Win+D and Win+1 to 9.
- It sets one Windows compatibility option for `Rainmeter.exe` (high-DPI scaling), so that the dock is sharp. This affects your other Rainmeter skins too: on a scaled display they may look smaller.

## Shortcuts

| Keys | What it does |
| --- | --- |
| Windows key | App grid |
| Win+X | Tools menu |
| Win+1 to 9 | Open a dock app |
| Win+D | Show desktop |
| Ctrl+Alt+G | Switch between frosted dark and liquid glass |
| Ctrl+Alt+B | Show or hide the Windows taskbar |
| Ctrl+Alt+N | Show or hide the sticky note |

Right-click an app on the dock to move it, unpin it or close its windows. All four glass styles are in the same menu under **Dock settings**. In the app grid, the **Aa** button changes the font.

Sizes are at the top of `GlassDock.ini`, under **easy to change**.

## Remove it

1. Right-click the green **H** tray icon called *GlassDock app grid* and choose **Exit**. Your taskbar and Windows key go back to normal.
2. Right-click the dock's thin top edge and choose **Unload skin**. If the sticky note is showing, right-click it and unload it too.
3. Delete the `GlassDock` folder.
4. To undo the compatibility option, right-click `Rainmeter.exe`, then **Properties > Compatibility > Change high DPI settings**, and untick the override.

## Good to know

- Version 1.0 has only been used on one Windows 11 laptop (1920×1080 at 125%). If something looks wrong on yours, please open an issue with your screen size and scaling.
- The dock stays on your main screen.
- The dock holds up to 40 apps.
- Nothing is sent anywhere. The live glass keeps a small picture of what is behind the dock in `@Resources`, and overwrites it as it goes. If you fork this, the `.gitignore` keeps that picture and your app list out of your repo.

## Licence

The code is under the [MIT licence](LICENSE). The fonts (Nunito, Figtree, Poppins, Plus Jakarta Sans and Outfit) are under the SIL Open Font License. Their licences are next to the font files. The font files were renamed inside so they don't clash with installed copies.

Built with help from Claude.
