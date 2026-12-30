# Working on Display TrueScale

A Swift Package Manager executable, wrapped into a menu bar `.app` by the Makefile. Swift 5 language mode, macOS 13+, Apple Silicon only.

## Commands

- `swift build -c release` — compile.
- `make app` — build `build/DisplayTrueScale.app` (ad-hoc signed).
- `make install` — install to `~/Applications`, enable start at login, launch.
- `make uninstall` — remove the app and its launch agent.
- `make dist SIGN_IDENTITY=… NOTARY_PROFILE=…` — Developer ID sign, notarize, staple, zip.

There is no test target. Verify a change by running the built binary:

- `.build/release/DisplayTrueScale --list` — prints displays, colour formats and modes without starting the UI.
- `.build/release/DisplayTrueScale --render-panel out.png [--expanded]` — renders the panel to a PNG, which is how to look at the UI without a screen capture.
- `DisplayTrueScale --set "<display>" <w>x<h>[@<hz>]` — drives the running app through the same code path as a click.

## Layout

- `PrivateAPI.swift` — bindings to private SkyLight, CoreDisplay, IOKit and DisplayServices calls. All private symbols live here.
- `Display.swift`, `DisplayMode.swift` — reading displays, modes and colour formats. The mode description is read by byte offset; the offsets are in `DisplayCatalog.ModeLayout`.
- `ModeSwitcher.swift` — selecting a mode or colour format.
- `DisplayOverride.swift` — writing and removing the per-model override file that unlocks 2x modes.
- `Brightness.swift` — native, DDC/CI and software (gamma) brightness backends.
- `DisplayStore.swift` — app state, the confirm-or-revert countdown, saved modes.
- `PanelView.swift`, `StatusController.swift`, `Icon.swift` — SwiftUI panel, status item, icons.
- `Preferences.swift`, `LoginItem.swift` — stored settings and the launch agent.
- `main.swift` — entry point, command-line flags, reconnect handling.

## Rules

- No comments in code. Names, types and structure carry the meaning.
- Never hard-code a monitor. Displays are identified by vendor, model and serial at run time.
- Any switch that can blank a screen must go through the confirm-or-revert countdown in `DisplayStore`.
- The app selects modes the system has, and `DisplayOverride.swift` asks macOS for more through a display override file. macOS decides what it creates; do not promise a specific mode in docs.
- `DisplayOverride` must merge with an existing override file and keep a backup, never replace one blindly.
- Private interfaces change between macOS releases. Validate what is read (see the density check in `DisplayCatalog`) and fail to an empty list, not a crash.
