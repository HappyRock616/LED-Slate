<img src="ledslate/branding/ledslate-icon-256.png" width="96" align="right" alt="LED Slate icon">

# LED Slate

**Your PC's lighting, dressed for every season. Automatically.**

![LED Slate](docs/images/hero.png)

LED Slate is a free, open-source RGB lighting app for Windows. Pick one of 13 prebuilt themes, or turn on
**Follow the calendar** and forget about it. Christmas lights go on for December, pumpkin and potion colours for
Halloween, and the seasons fill in everything between. It drives your fans, strips, pump, GPU and motherboard
headers from one place, with no manufacturer apps and no accounts.

Under the hood it's built on [OpenRGB](https://codeberg.org/OpenRGB/OpenRGB) 1.1, so it supports the same wide
range of RGB hardware, with a new interface on top.

## 13 prebuilt themes

![13 prebuilt themes](docs/images/themes.png)

Every theme comes with its own colours, effect, speed and brightness, tuned to look right on real fans:

| Seasons | Holidays |
|---|---|
| **Winter**: deep blue, ice and snow drifting by | **New Year's**: gold with champagne sparkles |
| **Spring**: fresh greens and blossom pastels | **Valentine's Day**: slow red and pink heartbeat |
| **Summer**: sun, sand and sea | **St. Patrick's Day**: shamrock greens with a little gold |
| **Fall**: falling leaves in orange, rust and gold | **Easter**: painted-egg pastels |
| | **Memorial, Labor & Veterans Day**: calm red, white and blue |
| | **Independence Day**: red, white and blue on the march |
| | **Halloween**: pumpkin, potion and slime |
| | **Thanksgiving**: warm harvest glow |
| | **Christmas**: red, green and white running lights |

One click applies a theme to the whole PC. You can still change its colours, effect and speed on the Lighting
tab afterwards.

## Calendar sync: automatic switching

![Follows the calendar](docs/images/calendar.png)

**Follow the calendar** is on from the first start, so a new install lights up in today's theme. Switch it off on
the Themes tab any time.

- **Holidays win over seasons** while they're on, then the season comes back by itself.
- **It switches at start-up and the moment the date changes**, so a PC left on overnight wakes up in the new theme.
- **Moving holidays are worked out every year**: Easter (computed, not a table), Thanksgiving week and the
  Memorial, Labor and Veterans Day weekends.
- **Your choice wins.** Pick any theme by hand and it stays until the next calendar change.
- The Themes tab always shows **today's pick** and marks the theme that's **on now**.

## Your PC, drawn live

![Your PC, drawn live](docs/images/case-setup.png)

On the Devices tab you build a picture of your own case:

1. Pick a case outline (dual chamber, mid tower or plain).
2. Drop fans, fan rows, LED strips, the GPU light, RAM, the pump and a logo onto it.
3. Drag each header onto every part it lights. While the page is open, each header on the real PC glows in its own
   colour, so you can see which is which. One header can light several parts, chained or split through a hub.

The Lighting tab then shows your case with live colours, and the PC effects follow the real layout, fan by fan.
A **colour check** and a per-header **R/G swap** fix LEDs that are wired with red and green the other way round.

**Hardware setups** keep the whole case drawing under a name: switch between setups, or **export** one to a file
and **import** it on another PC. Headers are matched to the new PC's devices by name, and loading a setup always
keeps the one you had as "Previous setup".

## Effects on every LED

![Effects on every LED](docs/images/effects.png)

- **Six effects:** static, breathing, wave, spectrum, chaser and starry night, with your own palette, speed,
  brightness and direction.
- **Runs on this PC or on the devices.** Per-LED effects stream from the PC. Or hand the theme to each device's
  built-in modes and LED Slate stays out of the way.
- **Profiles** with colour previews for each device. Deleted profiles go to the Recycle Bin.
- **Lives in the tray.** Close the window and the lighting keeps running. It starts with Windows and only runs once.
- **Five app colour themes**, dark and light, to match your desk.
- Keeps OpenRGB's **SDK server** (`--server`, port 6742) for apps that talk to OpenRGB.

## Get it

There's no installer yet. Build it from source:

1. Install MSVC 2022 Build Tools, Qt 6.8.3 (msvc2022_64) and jom, and set their paths in `ledslate\scripts\env.bat`.
2. Run `ledslate\scripts\build-ledslate.bat`.
3. Run `ledslate\scripts\install-ledslate.ps1`. It copies the app to `dist\LEDSlate`, adds Start-up and desktop
   shortcuts, and starts it.

If OpenRGB already starts with Windows, `ledslate\scripts\handover-from-openrgb.ps1` hands that over to LED Slate
(`-Undo` reverses it).

LED Slate is self-contained: it doesn't need OpenRGB installed and keeps its own settings and profiles in
`%APPDATA%\LED Slate`. On its first start it copies any settings and profiles from OpenRGB's folder
(`%APPDATA%\OpenRGB`), so your device settings carry over, and leaves that folder as it was.

Developer notes, the self-test and the tray stress test are in [ledslate/README.md](ledslate/README.md).

## A word of warning

LED Slate talks to RGB hardware through OpenRGB's reverse-engineered protocols. OpenRGB's
[warning](Documentation/OpenRGB-README.md#warning) applies here too: there's always some risk in sending data to
hardware whose protocol isn't officially documented.

## Credits and licence

LED Slate is a fork of [OpenRGB](https://codeberg.org/OpenRGB/OpenRGB) by Adam Honse and the OpenRGB contributors.
All the device support is theirs; LED Slate adds the interface, themes, calendar, case view and effect engine.
OpenRGB's original README is in [Documentation/OpenRGB-README.md](Documentation/OpenRGB-README.md).

GPL-2.0-or-later, the same as OpenRGB. See [LICENSE](LICENSE).
