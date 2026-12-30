# DDO Combat Meter

An independent Windows utility for Dungeons & Dragons Online. It reads the visible English Combat log using optical character recognition (OCR). Dungeon Helper is optional.

## [Download the community beta](https://github.com/Nightsun33/DDO-Combat-Meter/releases)

1. Under Assets, download **DDO-Combat-Meter-4.30.4.zip**. Extract all files.
2. Read **Quick start.txt** and open **DDO Combat Meter.cmd**.
3. Run DDO windowed or borderless. Keep the Combat tab visible and the meter clear of it.
4. Enter your character name, select the log text and click **Start**.

**New in 4.30.4** — Choose Documents, a portable folder beside the app or a custom location. See the [storage guide](docs/Quick-Start.md#choose-where-to-save) before moving your data.

**Overlay controls** — The dashboard stays on the Windows taskbar during overlay use. Press **Ctrl+Alt+H** to hide or show the overlay and **Ctrl+Alt+D** to restore the dashboard. [Optional diagnostic recordings](docs/Testing-Guide.md) let you replay a short encounter without FFmpeg.

## Guides and development

[Quick start](docs/Quick-Start.md) · [Troubleshooting](docs/Troubleshooting.md) · [Testing and feedback](docs/Testing-Guide.md) · [Changelog](CHANGELOG.md) · [Roadmap](ROADMAP.md)

The [4.30.4 source](src/DDO%20Combat%20Meter.cmd) contains the Windows launcher, PowerShell, embedded C# and regression checks in one file. Use the versioned application ZIP under Releases for the complete player package.

## What it tracks

Compare quest DPS, active DPS, peaks and past runs. Review weapon and spell criticals, sneak attacks, healing, repairs, Turn Undead and named companion damage. The overlay supports single-monitor play.

Results are estimates. Fast scrolling, cropped text and repeated messages can cause missing or duplicate hits. The meter cannot measure party damage absent from your own log. FFmpeg is optional for recorded video replay.

## Screenshots

### In-game overlay

![Lyall in Servants of the Overlord with the DPS overlay above the action and the Combat log at bottom left](images/overlay.png)

### Live meter and quest history

![Live dashboard showing spell criticals, active DPS and previous runs of Servants of the Overlord](images/live-meter.png)

### First launch

![Empty dashboard with Select log, Start and Use DDO layout controls](images/setup.png)

## Feedback

Report problems through GitHub Issues. Include the version, display resolution, capture settings and steps to reproduce. Keep private logs out of public issues. To share a run privately, export CSV before clicking End run and follow the submission README in the ZIP. Review files for character names and unrelated chat before sending.

This community project is independent of Standing Stone Games.



## Licence

Copyright (c) 2026 Nightsun33

The [MIT Licence](LICENSE) covers the DDO Combat Meter code and original documentation. It excludes screenshots, game assets and third-party trademarks.

