# JoystickPxg

<p align="center">
  <strong>🇺🇸 English</strong> | <a href="README.pt-BR.md">🇧🇷 Português (BR)</a>
</p>

**JoystickPxg** is a lightweight, zero-dependency **interactive HUD Widgets & universal controller/keyboard/mouse mapper** built in **AutoHotkey v2** for Windows.

Originally inspired by JoyToKey (with full support for DualShock 3 extra/hidden buttons and any USB/Bluetooth controller), it evolved into a complete **on-screen HUD Widget & macro automation toolkit** where **controller buttons, physical keyboard shortcuts, and clickable on-screen widgets stay synchronized in real time**.

---

## Table of Contents

- [How Widgets Work](#how-widgets-work)
- [Controller, Keyboard & Widget Synchronization](#controller-keyboard--widget-synchronization)
- [Key Features](#key-features)
- [Tech Stack](#tech-stack)
- [Project Structure](#project-structure)
- [Prerequisites & Getting Started](#prerequisites--getting-started)
- [Running Automated Tests](#running-automated-tests)
- [DualShock 3 & Game Compatibility Tips](#dualshock-3--game-compatibility-tips)
- [License](#license)

---

## How Widgets Work

A **Widget** is a frameless, always-on-top, transparent on-screen HUD element rendered directly over your game or desktop. Any item in your profile can become a Widget — whether it is bound to a **controller button** or created as a **standalone screen/keyboard Widget** (`+ Novo Widget` / *No Controller Required*).

### Widget Types

1. **Single-Action Widget (1 symbol)**
   - Created from **Simple Key**, **Key Combination** (`Ctrl+1`, `Shift+F2`, etc.), or **Mouse** actions.
   - Displays a single clickable symbol on screen with custom shape, color, text, photo, and optional cooldown timer.
2. **Step-Cycle Sequence Widget (N symbols)**
   - Created from **Macro / Sequence → `1 action per click (step_cycle)`**.
   - Automatically displays **one symbol per actionable step** (2, 3, 6, 8, 12+ symbols — no fixed cap).
   - Each press advances to the next step (`1 → 2 → ... → N → 1`), visually highlighting the active symbol (`+5px` growth + active color/photo highlight) and deactivating the previous one.
   - **Dynamic Button Overrides per Step:** each step can temporarily remap one or more *other* controller buttons while that step is active (e.g., Step 1 makes Button X cast Combo A; Step 2 makes Button X cast Combo B; Step 3 restores Button X's default action). Held keys are safely released on every transition.

### Visual Rendering, Shapes & Customization

- **Per-Pixel Transparency (`UpdateLayeredWindow` + GDI+ PARGB):**
  - 100% invisible, click-through window background (no dark box, no borders, no title bar).
  - Symbols default to **50% opacity** when inactive and highlight cleanly (`+5px` + vibrant border/photo) when active.
  - Uses `WS_EX_NOACTIVATE` so clicking any widget sends the action to your target window **without stealing game focus**.
- **6 Geometric Shapes:**
  - `Circle`, `Square`, `Rounded Square`, `Triangle`, `Diamond`, and `Hexagon` — configurable per widget (in the editor or via right-click `Forma do widget ▸`) and optionally overridden per individual item.
  - Photos, borders, cooldown overlays, and mouse hit-testing all follow the exact geometry of the chosen shape.
- **Colors, Custom Text & Photos:**
  - Quick color palette + native Windows color picker (`comdlg32.dll`) for inactive fill, active fill, and text color (with automatic luminance contrast).
  - Custom photos (`PNG`, `JPG`, `BMP`, `GIF`, `TIFF`) clipped cleanly to the shape (`Cover` or `Contain`), rendered at **50% opacity** when inactive and **90% opacity** when active, and cached in RAM so source files on disk are never locked.
  - When a photo is set without custom text, automatic key labels stay hidden for a clean icon look; typing custom text displays it on top.
- **Size & Orientation:**
  - Adjustable size slider (`22px`–`100px`) in the editor, plus **Vertical** or **Horizontal** orientation (toggleable in the editor or via right-click).
- **Cooldown Timers:**
  - Configurable in **seconds or minutes** both on the whole button and individually per step/item.
  - While on cooldown, symbols show a dark translucent mask, a progress indicator (radial arc on circles, progress bar on polygons), and a live countdown (`3:00`, `2:05`, `45s`).
  - Clicking an item on cooldown is blocked until ready; in `step_cycle` macros, controller presses automatically skip steps that are still cooling down and trigger the next ready step.
- **Lock Mode, Alignment Grid & Saved Layouts:**
  - **Lock Mode (`Bloquear widgets`):** disables dragging and right-click menus so widgets act strictly as clickable HUD triggers during gameplay. Toggle anytime from the **Widgets** menu bar.
  - **Alignment Grid (`Grid de alinhamento`):** full-screen click-through translucent guide (`20px` minor lines, `100px` major lines, screen center axes) with live magnetic snapping (`WM_MOVING`) to both the grid and sibling widget edges/centers, plus one-click **`Alinhar widgets agora`**.
  - **Saved Layouts (`Layouts salvos`):** save and switch between multiple named layouts per profile (restoring positions, sizes, shapes, orientations, and open/closed states).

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
                   (Updates active highlight +5px & cooldown countdown)
```

### How It Works in Practice

Suppose you have a Widget mapped to a controller button with a 3-step `step_cycle` (`Ctrl+1`, `Ctrl+2`, `Ctrl+3`), where each step changes another controller button's combo and starts a cooldown:

1. **Pressing the Controller Button:** executes the next ready step (e.g., sends `Ctrl+1` to the game), highlights Symbol #1 (`+5px`), applies Step #1's button overrides to your other controller buttons, and starts the cooldown.
2. **Pressing `Ctrl+1` Directly on the Physical Keyboard:** `KeyboardSync` registers passthrough hotkeys (`~^1`, `~F9`, etc.) using AutoHotkey's keyboard hook.
   - The physical `Ctrl+1` passes straight through to the game natively (never duplicated and never looping on synthetic keys sent by `ActionExecutor`).
   - Simultaneously, JoystickPxg detects it and synchronizes everything: highlights Symbol #1 on the Widget, positions the cycle so the next controller press triggers Step #2 (`Ctrl+2`), applies Step #1's button overrides, and starts the cooldown.
   - Only fires when the app is **Active** (not paused), matches the profile's **Target Window**, and ignores keys typed inside JoystickPxg's own configuration windows.
3. **Clicking Symbol #2 Directly on the Screen:** ensures the target window has focus (or keeps the current game focused via `WS_EX_NOACTIVATE`), sends `Ctrl+2`, highlights Symbol #2, applies Step #2's overrides, starts the cooldown, and queues Step #3 as next.

---

## Key Features

- **Universal Controller Detection (`+ Detectar Botão`):**
  - **HID Raw Input (`user32.dll` + `hid.dll`)**: background listening (`RIDEV_INPUTSINK`) across button usage pages, analog sticks, triggers, and D-Pad/Hat Switch.
  - **Raw Bit Discovery (`RAWBIT`)**: calibrates resting noise (such as DualShock 3 gyro/accelerometer) and detects raw bit changes directly in HID packets to capture hidden/extra buttons.
  - **Extended XInput (`XInputGetStateEx`, ordinal 100)**: detects all 15 XInput buttons **including PS / Guide (`0x0400`)**, triggers, and sticks.
  - **Legacy WinMM Fallback (`winmm.dll\joyGetPosEx`)**: extra compatibility for DirectInput/virtual gamepads.
- **Full Action Editor:**
  - **Simple Key** (*Hold*, *Tap*, *Toggle*, *Turbo*)
  - **Key Combination** (`Ctrl` / `Shift` / `Alt` / `Win` + key, with *Capture Combination*)
  - **Mouse** (Left/Right/Middle/X1/X2, Double Click, Scroll Up/Down, Auto-Click)
  - **Timed & Step-Cycle Macros** (non-blocking `SetTimer`-based execution: *Once*, *Repeat While Held*, *Toggle Loop*, and *1 Action per Click*)
- **Live Device Monitor (HID Debug):** inspect connected devices, real-time signals, and raw hexadecimal HID reports.
- **Profiles, Target Window & Global Pause:** JSON profiles in `profiles/*.json`, optional per-profile target window filter (e.g., `pxgme.exe`), system tray support, and global pause/resume hotkey (`Ctrl+Alt+P`).

---

## Tech Stack

- **Runtime / Language:** [AutoHotkey v2.0+](https://www.autohotkey.com/) (pure AHK v2, zero external libraries or build steps)
- **Graphics & Transparent Overlays:** Windows **GDI+** (`gdiplus.dll`) with `CreateDIBSection` (`PixelFormat32bppPARGB`) and **`UpdateLayeredWindow`** (`user32.dll`)
- **Input & Hardware APIs:** Win32 **Raw Input HID** (`user32.dll`, `hid.dll`), **XInput** (`xinput1_4.dll` / `xinput1_3.dll` via `XInputGetStateEx`), **WinMM** (`winmm.dll`), and native **AHK Keyboard Hook** (`Hotkey` passthrough)
- **Native System Dialogs:** `comdlg32.dll` (`ChooseColorW`), `dwmapi.dll`, and built-in Win32 `Gui` / `MenuBar` controls
- **Storage:** Custom pure-AHK UTF-8 **JSON** parser/serializer (`src/utils/Json.ahk`) storing profiles in `profiles/*.json` and local preferences in `settings.json`

---

## Project Structure

```text
JoystickPxg/
├── JoystickPxg.ahk                      # Application entry point & global hotkeys
├── README.md                            # Documentation (English)
├── README.pt-BR.md                      # Documentation (Portuguese - BR)
├── LICENSE                              # MIT License
├── settings.json                        # Local app settings & widget positions (gitignored)
├── profiles/
│   └── default.json                     # Default profile (mappings, widgets & saved layouts)
├── src/
│   ├── utils/
│   │   └── Json.ahk                     # Pure AHK v2 JSON parser and serializer
│   ├── input/
│   │   ├── HidRawInput.ahk              # HID Raw Input engine + RAWBIT discovery & calibration
│   │   ├── XInputEngine.ahk             # XInput polling engine with XInputGetStateEx (PS/Guide)
│   │   ├── WinMMJoystick.ahk            # Legacy WinMM (joyGetPosEx) fallback engine
│   │   └── KeyboardSync.ahk             # Physical keyboard passthrough (~) synchronizer
│   ├── core/
│   │   ├── ConfigManager.ahk            # JSON profiles, widget metadata, layouts & settings
│   │   ├── ActionExecutor.ahk           # Non-blocking executor, step_cycle, overrides & cooldowns
│   │   └── InputManager.ahk             # Unified input orchestrator & Detect mode
│   └── ui/
│       ├── MainWindow.ahk               # Main window, Widgets menu bar & live mapping table
│       ├── DetectDialog.ahk             # "+ Detectar Botão" wizard with resting calibration
│       ├── ActionEditor.ahk             # Key / Combo / Mouse / Macro & Widget HUD editor
│       ├── StepOverridesDialog.ahk      # Per-step dynamic button override configurator
│       ├── StepStyleDialog.ahk          # Per-item color, text, photo, shape & cooldown editor
│       ├── RotationWindow.ahk           # Layered transparent HUD widget renderer (6 shapes)
│       ├── RotationManager.ahk          # Multi-widget manager, magnetic snap & saved layouts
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
    └── test_widgets_shapes.ahk          # Standalone widgets, single-action widgets & all 6 shapes
```

---

## Prerequisites & Getting Started

### Prerequisites

- **Windows 10 or Windows 11**
- **[AutoHotkey v2.0+](https://www.autohotkey.com/)** installed

### Quick Start

1. Install **AutoHotkey v2**.
2. Run `JoystickPxg.ahk` (if your target game runs elevated, right-click `JoystickPxg.ahk` and choose **Run as administrator**).
3. **To map a controller button:**
   - Click **`+ Detectar Botão`**, hold still for ~0.4s during calibration, press the desired button/stick/D-Pad, and configure its action in the **Action Editor**.
4. **To create a standalone Widget (no controller needed):**
   - Click **`+ Novo Widget`** (on the toolbar or under **`Widgets → + Novo Widget`**), pick a **Simple Key / Combo / Mouse** or **Macro (`1 ação por clique`)**, choose the **Shape**, **Size**, and **Style / Photo**, then save.
5. **To organize your HUD:**
   - Open the **`Widgets`** menu bar to open/close widgets, enable **`Grid de alinhamento`** for magnetic snapping, save presets under **`Layouts salvos`**, and enable **`Bloquear widgets`** when you are ready to play.

---

## Running Automated Tests

All 11 test suites run directly under AutoHotkey v2 without external frameworks (393 assertions total):

```powershell
$ahk = "C:\Program Files\AutoHotkey\v2\AutoHotkey64.exe"
Get-ChildItem tests\test_*.ahk | ForEach-Object {
    $p = Start-Process -FilePath $ahk -ArgumentList "/ErrorStdOut", "`"$($_.FullName)`"" -Wait -PassThru -NoNewWindow
    Write-Host "$($_.Name) -> EXIT=$($p.ExitCode)"
}
```

You can also validate syntax/loading of the main script with:

```powershell
& "C:\Program Files\AutoHotkey\v2\AutoHotkey64.exe" /validate /ErrorStdOut JoystickPxg.ahk
```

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
