# JoystickPxg

<p align="center">
  <strong>🇺🇸 English</strong> | <a href="README.pt-BR.md">🇧🇷 Português (BR)</a> | <a href="https://jeypow.github.io/JoystickPxg/download">⬇️ Download (v1.1.1)</a> | <a href="https://jeypow.github.io/JoystickPxg/">📖 Tutorial Online (VitePress)</a>
</p>

**JoystickPxg** is a lightweight, zero-dependency **WeakAuras-inspired interactive HUD Widgets & universal controller/keyboard/mouse mapper** built in **AutoHotkey v2** for Windows.

Originally inspired by JoyToKey (with full support for DualShock 3 extra/hidden buttons and any USB/Bluetooth controller), it evolved into a complete **unified on-screen HUD Widget studio & macro automation toolkit** where **controller buttons, physical keyboard shortcuts, and clickable on-screen widgets stay synchronized in real time**.

---

## Table of Contents

- [WeakAuras-Inspired Interface & Widget Groups](#weakauras-inspired-interface--widget-groups)
- [How Widgets Work](#how-widgets-work)
- [Controller, Keyboard & Widget Synchronization](#controller-keyboard--widget-synchronization)
- [Key Features](#key-features)
- [Safe Updates, Assets & Installer](#safe-updates-assets--installer)
- [Tech Stack](#tech-stack)
- [Project Structure](#project-structure)
- [Prerequisites & Getting Started](#prerequisites--getting-started)
- [Running Automated Tests](#running-automated-tests)
- [Branching & Versioning (Gitflow)](#branching--versioning-gitflow)
- [DualShock 3 & Game Compatibility Tips](#dualshock-3--game-compatibility-tips)
- [License](#license)

---

## WeakAuras-Inspired Interface & Widget Groups

The main window (`MainWindow`) uses a **split-view WeakAuras-style layout** with a clean 3-color light palette (white background `#FFFFFF`/`#F1F5F9`, dark text `#1E293B`/`#475569`, green active accent `#16A34A`) and adjustable window transparency (`65%`–`100%`, default `88%`):

- **Left Sidebar (`SidebarTree`):**
  - Real-time search box filtering groups, widgets, and bound keys.
  - Quick creation buttons: **`+ Grupo`**, **`+ Widget`**, and **`+ Controle`**.
  - **Expandable Groups (`▾`/`▸`)** and an **Ungrouped (`Sem Grupo`)** section.
  - **True Drag-and-Drop:** drag any widget onto a group to move it in, between groups, or onto `Sem Grupo` to ungroup it.
  - **Customizable Icons:** pick any image (`PNG`, `JPG`, `ICO`, `BMP`) as the tree icon for a group or widget, or fall back to clean default icons (simple **folder** for groups, simple **circle** for widgets).
  - Double-click any group or widget to toggle it on screen; right-click for quick actions.
- **Right Contextual Inspector (`InspectorPanel`):**
  - **When a Group is selected (`Grupo` | `Posição & Grid`):**
    - Show/hide the entire group (or *"Só Este Grupo"* to switch exclusively to it).
    - **Independent Group Hotkeys Toggle:** enable or disable all keyboard/controller hotkeys for a group independently of whether its widgets are visible on screen (also available from the group's right-click menu; shows `[Hotkeys OFF]` in the sidebar when disabled).
    - **Drag Group Together (`Alt` to invert):** dragging any widget moves all widgets in the group together while keeping their relative layout; hold **`Alt` while dragging** to move a single widget independently (or toggle **`Mover grupo inteiro junto (Alt inverte)`** directly in the widget's right-click menu or Group panel).
    - **Group Scale (`40%`–`200%`):** scales all widgets inside the group in real time without altering each widget's base size.
    - Move the whole group with directional nudge buttons and snap/align the group to the Grid.
  - **When a Widget is selected (`Exibição` | `Ação / Gatilho` | `Macro / Passos` | `Temporizador & Fade` | `Geral`):**
    - Direct inline customization of every visual, trigger, macro, cooldown/fade, and organization property with live updates to open overlays.
- **Automatic Visibility Restore:** groups and standalone widgets left visible automatically reopen when starting JoystickPxg or switching profiles.
- **Widget Packs (`Pacotes de Widgets`):** legacy/quick-switch folder manager accessible from the `Widgets` menu bar (`Open Pack`, `Open Additive`, `Close Pack`).

---

## How Widgets Work

A **Widget** is a frameless, always-on-top, transparent on-screen HUD element rendered directly over your game or desktop. Any item in your profile can become a Widget — whether it is bound to a **controller button** or created as a **standalone screen/keyboard Widget** (`+ Widget` / *No Controller Required*).

### Widget Types

1. **Single-Action Widget (1 symbol)**
   - Created from **Simple Key**, **Key Combination** (`Ctrl+1`, `Shift+F2`, etc.), or **Mouse** actions.
   - Displays a single clickable symbol on screen with custom shape, width/height, opacity, color, text, photo, and optional cooldown/fade behavior.
2. **Step-Cycle Sequence Widget (N symbols)**
   - Created from **Macro / Sequence → `1 action per click (step_cycle)`**.
   - Automatically displays **one symbol per actionable step** (2, 3, 6, 8, 12+ symbols — no fixed cap).
   - Each press advances to the next step (`1 → 2 → ... → N → 1`), visually highlighting the active symbol (`+5px` growth + active color/photo highlight) and deactivating the previous one.
   - **Dynamic Button Overrides per Step:** each step can temporarily remap one or more *other* controller buttons while that step is active (e.g., Step 1 makes Button X cast Combo A; Step 2 makes Button X cast Combo B; Step 3 restores Button X's default action). Held keys are safely released on every transition.

### Visual Rendering, Shapes, Dimensions & Cooldown Fade

- **Per-Pixel Transparency (`UpdateLayeredWindow` + GDI+ PARGB):**
  - 100% invisible, click-through window background (no dark box, no borders, no title bar).
  - Adjustable **per-widget opacity (`10%`–`100%`, default `50%`)**.
  - Uses `WS_EX_NOACTIVATE` so clicking any widget sends the action to your target window **without stealing game focus**.
- **6 Geometric Shapes & Independent Dimensions:**
  - `Circle`, `Square`, `Rounded Square`, `Triangle`, `Diamond`, and `Hexagon` — configurable per widget and optionally overridden per individual item.
  - Independent **Width & Height (`22px`–`240px`)** with optional aspect-ratio lock (`W = H`), multiplied dynamically by the parent **Group Scale (`40%`–`200%`)**.
  - Photos, borders, cooldown overlays, and mouse hit-testing all follow the exact geometry of the chosen shape and dimensions.
- **Colors, Custom Text & Photos:**
  - Quick color palette + native Windows color picker (`comdlg32.dll`) for inactive fill, active fill, and text color (with automatic luminance contrast).
  - Custom photos (`PNG`, `JPG`, `BMP`, `GIF`, `TIFF`) clipped cleanly to the shape (`Cover` or `Contain`), cached in RAM so source files on disk are never locked.
- **Cooldown Timers & Fade Display Modes:**
  - Configurable in **seconds or minutes** both on the whole widget and individually per step/item.
  - Three extensible cooldown display modes (plus a live **`▶ Testar Temporizador / Fade na Tela`** preview button):
    1. **Always Visible (`always`):** stays visible with a dark translucent mask, progress indicator (radial arc on circles, progress bar on polygons), and live countdown (`3:00`, `2:05`, `45s`).
    2. **Show Only When Ready (`only_when_ready`):** hides immediately upon trigger (100% transparent & click-through while cooling down) and fades back in once the timer hits zero.
    3. **Hide on Trigger & Fade In While Recharging (`fade_in_during_cd`):** disappears upon trigger and smoothly fades back in from `0%` to its configured opacity as the cooldown progresses, displaying the remaining countdown seconds on top.
  - Clicking an item on cooldown is blocked until ready; in `step_cycle` macros, controller presses automatically skip steps that are still cooling down and trigger the next ready step.
- **Lock Mode, Alignment Grid & Saved Layouts:**
  - **Lock Mode (`Travado` / `Bloquear widgets`):** disables dragging and right-click menus so widgets act strictly as clickable HUD triggers during gameplay.
  - **Alignment Grid (`Grid`):** full-screen click-through translucent guide (`20px` minor lines, `100px` major lines, screen center axes) with live magnetic snapping (`WM_MOVING`) to both the grid and sibling widget edges/centers, plus one-click alignment.
  - **Saved Layouts (`Layouts salvos`):** save and switch between multiple named layouts per profile.

---

## Controller, Keyboard & Widget Synchronization

JoystickPxg keeps **three input channels** synchronized through a single state engine (`ActionExecutor` + `RotationManager` + `KeyboardSync`):

```text
  ┌─────────────────────┐        ┌──────────────────────┐        ┌──────────────────────┐
  │   Controller Input  │        │  Physical Keyboard   │        │   On-Screen Widget   │
  │ (HID / XInput / MM) │        │  (Passthrough  ~hk)  │        │ (Mouse Click on HUD) │
  └──────────┬──────────┘        └──────────┬───────────┘        └──────────┬───────────┘
             │                              │                               │
             ▼                              ▼                               ▼
     InputManager                   KeyboardSync                     RotationWindow
  (matches mapping &            (ignores synthetic keys,          (WS_EX_NOACTIVATE;
    target window)               respects pause/target)            focuses target if set)
             │                              │                               │
             └──────────────────────────────┼───────────────────────────────┘
                                            ▼
                                     ActionExecutor
                    • Sends key/combo/mouse (except physical keyboard)
                    • Advances step_cycle & applies step overrides
                    • Starts/enforces button & per-step cooldowns
                                            │
                                            ▼
                              RotationManager → Widgets
                   (Updates active highlight +5px, cooldown & fade)
```

### How It Works in Practice

1. **Pressing the Controller Button:** executes the next ready step (e.g., sends `Ctrl+1` to the game), highlights Symbol #1 (`+5px`), applies Step #1's button overrides to your other controller buttons, and starts the cooldown/fade.
2. **Pressing a Widget's Keyboard Trigger (`Gatilho do Teclado`):** any widget (standalone or controller-bound) can bind a custom keyboard shortcut (e.g., `G`, `F8`, `Alt+Q`) under the **`Ação / Gatilho`** tab. While JoystickPxg is active in the target window (`HotIf`), the physical key is **blocked and replaced** (`$` hook) by the widget's configured action/macro/cycle — and works normally outside the game or when paused.
3. **Pressing `Ctrl+1` Directly on the Physical Keyboard:** `KeyboardSync` registers passthrough hotkeys (`~^1`, `~F9`, etc.) using AutoHotkey's keyboard hook. The physical key passes natively to the game (never duplicated and never looping on synthetic keys) while synchronizing the HUD highlight, next cycle index, step overrides, and cooldown.
4. **Clicking Symbol #2 Directly on the Screen:** keeps or focuses the target window (`WS_EX_NOACTIVATE`), sends `Ctrl+2`, highlights Symbol #2, applies Step #2's overrides, starts the cooldown, and queues Step #3 as next.

---

## Key Features

- **Universal Controller Detection (`+ Controle`):**
  - **HID Raw Input (`user32.dll` + `hid.dll`)** with background listening (`RIDEV_INPUTSINK`) and **Raw Bit Discovery (`RAWBIT`)** with resting noise calibration (DualShock 3 gyro/extra buttons).
  - **Extended XInput (`XInputGetStateEx`, ordinal 100)** detecting all 15 XInput buttons **including PS / Guide (`0x0400`)**, triggers, and sticks.
  - **Legacy WinMM Fallback (`winmm.dll\joyGetPosEx`)** for DirectInput/virtual gamepads.
- **Full Action Support:** Simple Key (*Hold/Tap/Toggle/Turbo*), Key Combination (`Ctrl/Shift/Alt/Win`), Mouse (*Clicks/Double/Scroll/Auto-Click*), and Timed / Step-Cycle Macros (non-blocking `SetTimer`, with one-click **`Trocar Todos ms...`** bulk delay editor).
- **Live Device Monitor (`Monitor HID`):** inspect connected devices, live signals, and raw hexadecimal HID reports.
- **Profiles, Export/Import, Target Window & Global Pause:** self-contained JSON profiles in `profiles/*.json` (including each widget's exact screen coordinates in `widgetPositions` and portable `assets/` paths), 1-click **`Perfis → Exportar / Importar`** to share profiles between installations or friends, optional per-profile target window filter (e.g., `pxgme.exe`), system tray support, and global pause/resume hotkey (`Ctrl+Alt+P`).
- **Organized Assets Folder (`assets/`):** ready-to-use folders for button images (`assets/buttons/{skills,items,teleports,custom}`) and sidebar icons (`assets/icons/{groups,widgets}`), opened automatically by the image pickers.
- **Built-in Safe Auto-Updater & Installer (`Atualizações`):** automatically checks `version.json` on GitHub at startup (or manually via the menu/tray) and updates ONLY the application engine while strictly preserving `profiles/`, `assets/`, and `settings.json`.

---

## Safe Updates, Assets & Installer

JoystickPxg separates the **application engine** (`JoystickPxg.ahk`, `src/`, `version.json`, docs) from **user data** (`profiles/`, `assets/`, `settings.json`) so you can publish bugfixes without anyone losing their configurations or images:

- **In-App Update Checker & Updater (`src/core/UpdateManager.ahk`):**
  - Checks the remote `version.json` on GitHub automatically at startup (configurable under **`Atualizações → Verificar automaticamente ao iniciar`**) or on demand via **`Atualizações → Verificar atualizações agora...`**.
  - When a newer version is detected, displays a friendly prompt showing the release notes and confirming that `profiles/`, `assets/`, and `settings.json` will remain untouched.
  - Downloads and extracts the update package into a temporary folder, replaces only engine files, ensures `assets/` subfolders exist, and restarts the app.
- **Inno Setup Installer & Release Packager:**
  - `installer/JoystickPxg.iss` installs to `{localappdata}\JoystickPxg` (no admin required) with `onlyifdoesntexist uninsneveruninstall` rules protecting `profiles/`, `assets/`, and `settings.json`.
  - Run `powershell -ExecutionPolicy Bypass -File scripts\build_release.ps1` to generate a clean portable ZIP (`installer/v<ver>/JoystickPxg-v<ver>-portable.zip`) and, when Inno Setup 6 (`ISCC.exe`) is installed, compile `installer/v<ver>/JoystickPxg-Setup-v<ver>.exe` inside a dedicated version folder.

---

## Tech Stack

- **Runtime / Language:** [AutoHotkey v2.0+](https://www.autohotkey.com/)
- **Modern Main Window:** Embedded **Microsoft Edge WebView2** via [`WebViewToo`](src/lib/WebViewToo/WebViewToo.ahk) (MIT) with 100% offline HTML/CSS/JS UI (`src/ui/web/`), Dark/Light accessible theme toggle, and automatic fallback to classic Win32 `MainWindow.ahk`
- **Graphics & Transparent Overlays:** Windows **GDI+** (`gdiplus.dll`) with `CreateDIBSection` (`PixelFormat32bppPARGB`) and **`UpdateLayeredWindow`** (`user32.dll`)
- **Input & Hardware APIs:** Win32 **Raw Input HID**, **XInput** (`XInputGetStateEx`), **WinMM**, and native **AHK Keyboard Hook** (`Hotkey` passthrough)
- **Storage:** Custom pure-AHK UTF-8 **JSON** parser/serializer (`src/utils/Json.ahk`) storing profiles in `profiles/*.json` and local preferences in `settings.json`

---

## Project Structure

```text
JoystickPxg/
├── JoystickPxg.ahk                      # Application entry point & global hotkeys
├── version.json                         # Current app version & remote update manifest
├── README.md                            # Documentation (English)
├── README.pt-BR.md                      # Documentation (Portuguese - BR)
├── LICENSE                              # MIT License
├── settings.json                        # Local app settings & widget positions (gitignored)
├── assets/                              # User button images & sidebar icons (preserved on updates)
│   ├── README.md                        # Assets folder guide
│   ├── buttons/{skills,items,teleports,custom}/
│   └── icons/{groups,widgets}/
├── profiles/
│   └── default.json                     # Default profile (mappings, groups, widgets & layouts)
├── installer/
│   └── JoystickPxg.iss                  # Inno Setup 6 installer (preserves profiles/, assets/ & settings.json)
├── scripts/
│   └── build_release.ps1                # Portable ZIP & Inno Setup release packager
├── .github/
│   └── workflows/
│       └── deploy-docs.yml              # GitHub Actions workflow deploying VitePress docs to GitHub Pages
├── docs/
│   ├── .vitepress/                      # VitePress Cookbook config, custom theme & interactive Vue demos
│   ├── public/                          # Official 2-color SVG logo, favicon & real app screenshots
│   ├── tutorial/                        # 5-lesson hands-on Cookbook tutorial (zero to full HUD)
│   ├── guia/                            # Getting started & interactive interface tour (pt-BR)
│   ├── widgets/                         # Groups, shapes/photos, cooldown/fade & grid guides
│   ├── acoes/                           # Actions, macros/rotations/overrides & input sync guides
│   ├── sistema/                         # Profiles, safe updates/installer & FAQ guides
│   └── superpowers/
│       ├── specs/                       # Design specifications
│       └── plans/                       # Implementation plans
├── src/
│   ├── assets/
│   │   ├── app_icon.ico                 # Official 2-color multi-resolution app, tray & installer icon
│   │   └── app_icon.svg                 # Vector master logo (light + dark variant)
│   ├── utils/
│   │   └── Json.ahk                     # Pure AHK v2 JSON parser and serializer
│   ├── input/
│   │   ├── HidRawInput.ahk              # HID Raw Input engine + RAWBIT discovery & calibration
│   │   ├── XInputEngine.ahk             # XInput polling engine with XInputGetStateEx (PS/Guide)
│   │   ├── WinMMJoystick.ahk            # Legacy WinMM (joyGetPosEx) fallback engine
│   │   └── KeyboardSync.ahk             # Physical keyboard passthrough (~) synchronizer
│   ├── core/
│   │   ├── ConfigManager.ahk            # JSON profiles, widgetGroups, widgetPacks, layouts & settings
│   │   ├── UpdateManager.ahk            # GitHub version checker & safe in-place updater
│   │   ├── ActionExecutor.ahk           # Non-blocking executor, step_cycle, overrides & cooldowns
│   │   └── InputManager.ahk             # Unified input orchestrator & Detect mode
│   ├── lib/
│   │   └── WebViewToo/                  # Embedded Microsoft Edge WebView2 wrapper for AutoHotkey v2
│   └── ui/
│       ├── ThemeHelper.ahk              # App icon, window opacity & GDI+ tree icons
│       ├── SidebarTree.ahk              # Classic Win32 group/widget tree (fallback & tests)
│       ├── InspectorPanel.ahk           # Classic Win32 tabbed editor (fallback & tests)
│       ├── MainWindow.ahk               # Classic Win32 main window (automatic fallback if WebView2 unavailable)
│       ├── WebMainWindow.ahk            # Modern WebView2 main window & bidirectional JSON bridge
│       ├── web/                         # Offline PokeXGames-inspired HTML/CSS/JS UI (index.html, app.css, app.js)
│       ├── DetectDialog.ahk             # Controller button detection wizard with resting calibration
│       ├── ActionEditor.ahk             # Standalone action editor (used for step overrides)
│       ├── StepOverridesDialog.ahk      # Per-step dynamic button override configurator
│       ├── StepStyleDialog.ahk          # Per-item color, text, photo, shape & cooldown editor
│       ├── WidgetPacksDialog.ahk        # Widget packs quick-switch modal
│       ├── RotationWindow.ahk           # Layered HUD renderer (6 shapes, w×h, opacity & fade)
│       ├── RadialRingWindow.ahk         # OPie-style radial ring menu (glowing ring, pointer & cooldowns)
│       ├── GroupAnchorWindow.ahk        # Floating clickable Folder/Group button that opens the radial ring
│       ├── RotationManager.ahk          # Multi-widget/group manager, radial rings, dragTogether & snap
│       ├── GridOverlay.ahk              # Full-screen click-through alignment grid overlay
│       └── DeviceMonitor.ahk            # Live device monitor & raw HID hex debugger
└── tests/
    ├── test_rotation.ahk                # Core widget/config/window persistence & lifecycle tests
    ├── test_macro_cycle.ahk             # Step-cycle macro order, wrap & sync tests
    ├── test_step_overrides.ahk          # Dynamic per-step button overrides & key safety tests
    ├── test_multi_rotation.ahk          # Multi-window simultaneous widgets & orientation tests
    ├── test_circle_style.ahk            # Custom colors, text contrast & style dialog tests
    ├── test_rotation_click_lock.ahk     # Target-window click execution, WS_EX_NOACTIVATE & lock
    ├── test_circle_image.ahk            # Photo clipping, cover/contain math & RAM cache tests
    ├── test_cooldown.ahk                # Button & per-step cooldown logic, skipping & UI tests
    ├── test_keyboard_sync.ahk           # Physical keyboard passthrough sync & guard tests
    ├── test_grid_layouts.ahk            # Magnetic grid snapping, GridOverlay & layout persistence
    ├── test_widgets_shapes.ahk          # Standalone widgets, single-action widgets & all 6 shapes
    ├── test_widget_packs.ahk            # Widget packs CRUD, 1-click switch & additive open tests
    ├── test_widget_groups.ahk           # Hierarchical widgetGroups CRUD, exclusivity & migration
    ├── test_widget_fade_groups.ahk      # w×h dimensions, group scale, fade modes & dragTogether
    ├── test_weakaura_ui.ahk             # ThemeHelper, SidebarTree, InspectorPanel & MainWindow tests
    ├── test_keyboard_trigger.ahk        # Blocking keyboard triggers ($ + HotIf), dedup & UI tests
    ├── test_updater.ahk                 # Semver comparison, manifest parsing & safe update preservation tests
    └── test_profile_export.ahk          # Profile-stored widgetPositions, legacy migration & Export/Import tests
```

---

## Prerequisites & Getting Started

### Prerequisites

- **Windows 10 or Windows 11**
- **[AutoHotkey v2.0+](https://www.autohotkey.com/)** installed

### Quick Start

1. Install **AutoHotkey v2**.
2. Run `JoystickPxg.ahk` (if your target game runs elevated, right-click `JoystickPxg.ahk` and choose **Run as administrator**).
3. **Create a Group or Widget:** click **`+ Grupo`**, **`+ Widget`** (standalone screen/keyboard), or **`+ Controle`** (detect a controller button) in the left sidebar.
4. **Organize with Drag-and-Drop:** drag widgets into any group or into `Sem Grupo`, and click any group or widget to customize its appearance, size, opacity, actions, macros, and cooldown/fade in the right panel.
5. **Align & Lock:** toggle **`Grid`** in the top bar for magnetic alignment, scale or move entire groups from the Group panel, and enable **`Travado`** when you are ready to play.

---

## Running Automated Tests

All **18 test suites** run directly under AutoHotkey v2 without external frameworks (**770 assertions total**):

```powershell
$ahk = "C:\Program Files\AutoHotkey\v2\AutoHotkey64.exe"
Get-ChildItem tests\test_*.ahk | ForEach-Object {
    $p = Start-Process -FilePath $ahk -ArgumentList "/ErrorStdOut", "`"$($_.FullName)`"" -Wait -PassThru -NoNewWindow
    Write-Host "$($_.Name) -> EXIT=$($p.ExitCode)"
}
```

Validate syntax/loading of the main script:

```powershell
& "C:\Program Files\AutoHotkey\v2\AutoHotkey64.exe" /validate /ErrorStdOut JoystickPxg.ahk
```

---

## Branching & Versioning (Gitflow)

This repository follows a **Gitflow-style** workflow:

- `main`: stable, production-ready releases.
- `teste`: integration and testing branch where new features and fixes are validated.
- `release/*` (e.g., `release/v1.0.0`): release candidate branches cut from `teste` for final verification before merging into `main`.
- `feature/*` / `fix/*`: short-lived branches merged into `teste`.

---

## DualShock 3 & Game Compatibility Tips

- **Using `DsHidMini`:** `DS4`, `SDF`, and `SXS` modes expose buttons via HID; `XInput` mode exposes buttons via XInput (with PS button support through `XInputGetStateEx`).
- **PS button opening Windows Game Bar:** disable it under *Windows Settings → Gaming → Game Bar → "Open Game Bar using this button on a controller"*.
- **If a game ignores simulated keys:**
  - Keep **Envio** set to **`Event (Jogos)`** in the top bar.
  - Run `JoystickPxg.ahk` **as Administrator** if the game also runs elevated.

---

## License

This project is licensed under the terms of the [LICENSE](LICENSE) file.
