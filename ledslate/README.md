# LED Slate

LED Slate is an RGB lighting app for Windows. It is a fork of [OpenRGB](https://codeberg.org/OpenRGB/OpenRGB) 1.1:
the OpenRGB device back end, with a new Qt Quick user interface on top (branch `ledslate`).

## What's different from OpenRGB

- **Lighting:** effects (static, breathing, wave, spectrum, chaser, starry night), colours and palettes. Effects run
  either on the PC (per-LED) or in the devices' own built-in modes.
- **Themes:** seasons and US holidays, and a calendar that picks one. A new install follows it and runs the lights from the PC (`UseNewInstallDefaults` in `Backend.cpp`); an update never changes a look that's already set. Moving themes use the chaser (3-LED blocks of pure colour along each header); the self-test applies every theme and checks its pace and the colours each header gets. Raise `revision` in `LightingThemes.qml` when themes change, so the calendar applies the new version.
- **Colours:** palette colours are screen colours; `EffectEngine::LedColor` converts them for LEDs (which have no gamma), so orange stays orange and pastels don't turn white.
- **Profiles:** colour previews for each device, plus edit, rename, replace and delete. Deleted profiles go to the
  Recycle Bin.
- **Devices, case setup:**
  1. Pick a case outline.
  2. Drag fans, fan rows, strips, the GPU light, RAM, pump and logo onto it.
  3. Drag each colour-coded header onto every part it lights. While this page is open, every header on the real PC
     glows in its own constant colour. A header chained through several parts (say a fan row and the pump) shares
     its LEDs between them in chain order. Fans get a share each by default, and you can change the order and the
     LED count of each part.

  The layout is saved, drawn live on the Lighting tab, and used as LED positions by the PC effects.
- **Hardware setups** (Devices tab): the case setup saved by name in `%APPDATA%\LED Slate\hardware\`, and
  exported to / imported from a `.json` file. Header keys are `<device>|<location>/<zone>`; a saved header that
  isn't found is matched again to the one found header with the same device name and zone number (another PC, or
  a USB device on another port). Load and import keep the current setup as "Previous setup". Replaced or deleted
  setup files go to the Recycle Bin (in the self-test: to `selftest-recycled\` in its throwaway config).
- **Runs once:** a second launch only shows the running window. Closing the window keeps LED Slate in the tray.
- **SDK server:** `--server` keeps OpenRGB's SDK server (port 6742) for apps that talk to OpenRGB.
- **Own settings folder:** `%APPDATA%\LED Slate\LEDSlate.json` plus `profiles\`, not OpenRGB's folder. The first
  start copies an existing `%APPDATA%\OpenRGB` (settings and profiles) and never changes it
  (`ResourceManager.cpp`, `#ifdef LEDSLATE_UI`). OpenRGB doesn't need to be installed.

The UI is a single include (`ledslate/ledslate.pri`) plus small `#ifdef LEDSLATE_UI` hooks in `startup/` and `ResourceManager.cpp`, so upstream
OpenRGB merges stay small.

## Build and test (Windows)

Needs MSVC 2022 Build Tools, Qt 6.8.3 (msvc2022_64) and jom. Set their paths in `ledslate/scripts/env.bat`.

| Script | What it does |
| --- | --- |
| `ledslate\scripts\build-ledslate.bat` | qmake + jom + windeployqt, then a dependency check (fails on any missing DLL) |
| `ledslate\scripts\selftest.ps1` | Runs the app invisibly with OpenRGB's fake debug devices: calendar, identify colours, drag and drop, case layout, effect engine, a fast slider drag, the look a new or older install starts with, and the first-start copy of OpenRGB settings (in a sandbox `%APPDATA%`). Saves screenshots. Exit code 0 means it passed |
| `ledslate\scripts\run-ledslate.ps1` | Runs the build on real hardware and prints the log |
| `ledslate\scripts\install-ledslate.ps1` | Copies the build to `dist\LEDSlate`, adds Startup and desktop shortcuts, and starts it |
| `ledslate\scripts\handover-from-openrgb.ps1` | Stops OpenRGB starting at login (`-Undo` reverses it) |
| `ledslate\scripts\traytest.ps1` | Tray stress test on the real desktop: sends a running copy the tray messages Windows sends for right-click, left-click and double-click and checks it survives. Start a build copy with `LEDSLATE_TRAYTEST=1` (it then runs beside the installed copy and also opens the Profiles submenu on each right-click) |
| `ledslate\marketing\make-marketing.ps1` | Builds the README images in `docs\images` from a self-test screenshot folder |

Logs go to `logs\` next to the exe. A crash writes a minidump there and logs the call stack. A copy running from the
build folder shows "LED Slate (test build)" as its tray tooltip.

## Licence

GPL-2.0-or-later, the same as OpenRGB. See `LICENSE`.
