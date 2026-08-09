# Chrome Remote Desktop Toggler

A small Windows GUI for switching a 16:10 primary display between two Chrome Remote Desktop-friendly presets:

| Preset | Display scaling | Brightness | Audio |
| --- | --- | --- | --- |
| 3840 × 2400 | 200% | 25% | Muted |
| 2560 × 1600 | 200% | Minimum | Muted |

Each preset applies 200% Windows display scaling to the primary display and verifies the value after Windows accepts the change. It does not use Windows custom scaling.

## Usage

1. Download both `Display Mode Switcher.cmd` and `Display Mode Switcher.ps1` into the same folder.
2. Double-click `Display Mode Switcher.cmd`.
3. Choose a preset from the small window.

The `.cmd` file launches the PowerShell UI with a process-scoped execution-policy bypass, so it also works on machines where double-clicking a `.ps1` file is blocked.

## Requirements and behavior

- Windows 10 or Windows 11.
- The primary display and graphics driver must support both resolutions.
- The primary display must support 200% Windows display scaling.
- Built-in laptop displays normally expose brightness control through Windows Management Instrumentation (WMI).
- External monitors that do not expose software brightness control will keep their current brightness; the UI reports this condition.
- The default playback device is forced to muted for either preset.
