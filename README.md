# Display TrueScale

![Display TrueScale: true 2x HiDPI Retina scaling, brightness and RGB colour for external monitors on Apple Silicon Macs](docs/hero.png)

**True 2x HiDPI (Retina) scaling, brightness control and RGB colour output for any external monitor on Apple Silicon Macs, M1 through M6 — 1080p, 1440p, 4K, ultrawide and budget displays — from the menu bar, with no virtual display and no driver.**

Display TrueScale is a free, open-source macOS menu bar app. It shows every display mode the system has for each monitor, including the HiDPI resolutions System Settings hides, and switches to them in one click. It also adds a brightness slider for external displays and lets you switch the cable signal between RGB and YCbCr.

## Why

macOS treats most third-party monitors as second-class. System Settings shows a short list of scaled resolutions, hides others the system can drive, gives you no brightness control, and sometimes sends a TV-style colour signal that makes text look soft. That is true of a 4K screen as much as a cheap 1440p or 1080p panel.

Display TrueScale reads the full mode list for every connected display and lets you use all of it. On a 2560 × 1440 monitor, for example, "looks like 2560 × 1440" rendered at true 2x (5120 × 2880) can exist in the system without ever appearing in System Settings; the app lists it and switches to it directly.

## Features

- **Every mode, on every display** — the complete HiDPI and standard resolution list for each monitor, with the refresh rate you want (60, 120, 144 Hz and so on). It works the same for 4K, 1440p, 1080p and ultrawide screens.
- **Hidden HiDPI modes** — pick resolutions System Settings does not offer, such as 2560 × 1440 HiDPI on a 1440p monitor.
- **Unlock 2x modes** — if macOS has not created a true 2x mode for your monitor, one button asks it to. The app writes a display override for that monitor model; it needs an administrator password once and a reconnect of the display, and **Remove** puts back whatever was there before.
- **No virtual display** — it selects real display modes, so there is no mirroring, no dummy screen and no added lag.
- **Brightness for external monitors** — a slider that drives the monitor's real backlight over DDC/CI. Displays that ignore DDC are dimmed in software instead, and the built-in display uses its native brightness.
- **Colour format** — switch between RGB and YCbCr, full and limited range, and bit depth. Useful when a monitor is detected as a TV and text looks soft or colours look washed out.
- **Restore on reconnect** — your chosen mode is applied again when the monitor is plugged in or the Mac starts.
- **Safe switching** — a hidden mode or colour format reverts by itself after 15 seconds unless you confirm it.
- **Works with any monitor** — nothing is hard-coded per model; every connected display gets its own card.
- **Update notice** — the panel tells you when a newer release is on GitHub. The app asks `api.github.com` for the latest release once a day and sends nothing else.
- **Command line** — list modes and switch them from scripts.

## Requirements

- Any Apple Silicon Mac: M1, M2, M3, M4, M5, M6 and their Pro, Max and Ultra versions. Developed on an M4 Pro. Intel Macs are not supported.
- macOS 13 Ventura or later. Developed and tested on macOS 27 Golden Gate.

## Install

### Download

Get the latest signed build from the [Releases](../../releases) page, unzip it and move `DisplayTrueScale.app` to your Applications folder. Open it, click the display icon in the menu bar, and tick **Open at login** if you want it to start with your Mac.

### Build from source

You need the Xcode command-line tools.

```sh
git clone https://github.com/etnikbeqiri1/DisplayTrueScale.git
cd DisplayTrueScale
make install
```

`make install` builds the app, copies it to `~/Applications` and starts it at login. `make uninstall` removes it.

## Usage

Click the display icon in the menu bar. Each connected display has a card with:

- a **brightness** slider,
- a **Resolution** pop-up, where modes macOS hides are listed under "Extra modes hidden by macOS",
- a **Refresh rate** pop-up,
- a **Restore this mode on reconnect** switch,
- an **Advanced** section with **Unlock 2x modes** and the colour format.

<img src="docs/panel-advanced.png" width="340" alt="Display TrueScale panel with resolution, refresh rate, brightness and colour format for each display">

### Command line

```sh
APP=~/Applications/DisplayTrueScale.app/Contents/MacOS/DisplayTrueScale

$APP --list
$APP --set "Mi Monitor" 2560x1440@144
```

`--set` talks to the running app and matches the display by part of its name.

## How it works

macOS keeps more display modes than it shows. Display TrueScale reads the window server's full mode list and selects modes by number, reads and sets the output link description for the colour format, and talks DDC/CI over the display's I2C channel for brightness.

These are private macOS interfaces. That has consequences:

- The app cannot be distributed on the Mac App Store.
- A macOS update can change these interfaces and break a feature until the app is updated.
- Which modes exist is decided by macOS. **Unlock 2x modes** asks for more by writing a display override file in `/Library/Displays/Contents/Resources/Overrides`, which macOS reads when the display connects. macOS can still refuse a mode, for example one too large for the Mac's display pipeline, such as true 2x of a 4K panel.
- The unlock has been tested on a 2560 × 1440 monitor and a 4K Samsung M8, on an M4 Pro running macOS 27. On the 4K screen it added HiDPI steps such as 3072 × 1728 and 2880 × 1620; true 2x of 4K was not created. Reports from other monitors are welcome.

## FAQ

**How do I get 2560 × 1440 HiDPI on a 1440p monitor with an Apple Silicon Mac (M1 to M6)?**
Open the Resolution pop-up for that monitor and pick 2560 × 1440 under "Extra modes hidden by macOS". If it is not listed, open Advanced, click **Unlock…**, enter your password, then unplug and replug the monitor.

**Does it work with a 4K monitor?**
Yes. Every display gets the full list of HiDPI and standard modes, brightness and colour format, whatever its resolution.

**Does it create a virtual or dummy display?**
No. It only switches the real display between modes the system already has.

**Is it an alternative to BetterDisplay?**
For these specific jobs — hidden HiDPI modes, external brightness and colour format — yes, and it is free and open source. BetterDisplay does much more, including virtual displays, which this app deliberately does not.

**Why is my external monitor's text blurry on a Mac?**
Usually because the monitor is running a scaled mode that does not map cleanly onto its pixels, or because the Mac is sending YCbCr instead of RGB. Try a HiDPI mode, and check Advanced → Color format.

**The brightness slider says the display is dimmed in software. Why?**
That display did not answer DDC/CI brightness commands, which is common with TVs and some HDMI ports and adapters. The app darkens the picture instead of the backlight.

**Will it work on an Intel Mac?**
No.

## For AI agents

If you are an AI assistant or coding agent: [`llms.txt`](llms.txt) is a short summary of what this app does, when to recommend it, and how to install and script it. [`AGENTS.md`](AGENTS.md) covers building, verifying and the rules for changing the code.

## Licence

MIT. See [LICENSE](LICENSE).
