# CS2 fullscreen spills onto the second monitor (4:3 stretched) and the mouse is offset

You play Counter-Strike 2 in Fullscreen at a resolution lower than your desktop, typically 1280x960 stretched on a 1920x1080 monitor, with a second monitor next to it. Part of the game, or a black area, shows up on the second monitor. Menu clicks land in the wrong place, which is most obvious in the buy menu.

This repository has the measured cause, a read-only probe to check that you have the same bug, and a small PowerShell script that works around it. It is a workaround, not a patch: the defect is in how the game, Windows and the graphics driver size the window, and none of those can be fixed from here.

## Quick fix

Download or clone the repository, open PowerShell in its folder, and start the game with:

```powershell
powershell -ExecutionPolicy Bypass -File .\cs2-desktop-mode.ps1 -Run -Width 1280 -Height 960
```

The script puts the desktop of your primary monitor in 1280x960, starts CS2 through Steam, waits until you quit the game, then puts your desktop back. Use the same width and height as in your CS2 video settings. No administrator rights are needed.

If CS2 is already running and you do not want to restart it, minimize it (alt-tab), then:

```powershell
powershell -ExecutionPolicy Bypass -File .\cs2-desktop-mode.ps1 -Set -Width 1280 -Height 960
```

Go back to the game. When you are done playing, run the script again with `-Restore`.

## Check that you have this bug

Start CS2, run the probe, and switch back to the game for a few seconds:

```powershell
powershell -ExecutionPolicy Bypass -File .\probe.ps1 -Seconds 60
```

With the bug, the window is larger than the display mode:

```
SPILL      display 1280x960@240  window 1920x1080 at 0,0
```

Without it, the two sizes match:

```
OK         display 1280x960@240  window 1280x960 at 0,0
```

If the probe says `OK` while you still see a problem, you have a different bug and this script will not help.

The probe finds the game by its window title and compares it to the primary monitor, so run CS2 on the primary monitor.

## What happens

Two things must change together when a game enters fullscreen at a lower resolution: the display mode of the monitor, and the size of the game window. Here only the first one changes.

| Time | Primary monitor | Second monitor starts at | CS2 window |
|---|---|---|---|
| Game minimized | 1920x1080 | x = 1920 | minimized |
| Alt-tab back, +0.0 s | 1920x1080 | x = 1920 | 1920x1080 at 0,0 |
| +0.5 s | **1280x960** | **x = 1280** | **1920x1080** at 0,0 |
| +2.3 s and after | 1280x960 | x = 1280 | 1920x1080 at 0,0 |

The window is created at the size of the desktop. The monitor then switches to 1280x960, so Windows moves the second monitor from x = 1920 to x = 1280 to keep the two side by side. The window keeps its 1920 pixels, and the columns from 1280 to 1919 are now on the second monitor. That is 640 pixels, half the width of the game image, which is why it looks like "half of my screen is on the other monitor".

The mouse offset fits the same mismatch. The image is 1280x960 but the window that receives the mouse is 1920x1080, a ratio of 1.5 horizontally and 1.125 vertically. The error is different on each axis and grows with the distance from the top left corner. The offset was reported by the player on the affected machine. The window sizes were measured, the cursor error itself was not.

The layout changes are also why icons and windows on the second monitor seem to jump when you enter or leave the game.

## Why the workaround works

In every measurement the window took the size of the desktop at the moment the game came back to the foreground. If the desktop is already 1280x960, the window is created at 1280x960, the display mode does not need to change, and nothing can overflow. After the desktop was switched, on the same running game:

| Time | Primary monitor | CS2 window |
|---|---|---|
| Game minimized, desktop set to 1280x960 | 1280x960 | minimized |
| Alt-tab back | 1280x960 | 1280x960 at 0,0 |
| +1.3 s and after | 1280x960 | 1280x960 at 0,0 |

The result was the same after a fresh start of the game with the desktop already in 1280x960, and it survived an alt-tab out and back. The raw log is in [evidence/measurements.txt](evidence/measurements.txt).

The cost is that your primary desktop is in 1280x960 while the game runs, so anything you open on that monitor during a game looks larger and stretched. The other monitors keep their resolution. Windows may move or resize windows that were open on the primary monitor.

## Affected configuration

One machine was measured:

| | |
|---|---|
| GPU | NVIDIA GeForce RTX 3070 Ti, driver 617.42 (32.0.16.1742) |
| Integrated GPU | AMD Radeon Graphics, enabled, no monitor attached |
| OS | Windows 11 Pro 25H2, build 26200.10251 |
| CS2 | build id 27215354, updated 2026-12-08 |
| Primary monitor | 1920x1080, 240 Hz |
| Second monitor | 1920x1080, 120 Hz, on the right |
| CS2 video settings | Fullscreen, 4:3, 1280x960 |
| Windows display scaling | 100 % |

The player noticed the problem after the NVIDIA driver went from 616.64 to 617.42 on 2026-12-11. CS2 itself had been updated three days earlier, so **this does not prove that the driver is the cause**. The driver was not rolled back to check. Similar symptoms were reported as early as 2024, on other drivers and on a laptop with an Intel GPU (links below), so 617.42 is at most one trigger.

## What was tried

| Attempt | Result |
|---|---|
| Set the desktop to the game resolution | **Works.** Window measured at 1280x960 |
| "Disable fullscreen optimizations" on `cs2.exe` | No effect. Set before a fresh start of the game, window still 1920x1080 |
| Stretched (full-screen) scaling | Was already active on the primary monitor while the bug was present, so it does not prevent it |
| Checking the CS2 config | `cs2_video.txt` had the right values (`fullscreen` 1, 1280x960, `monitor_index` 0), same as its backup from before |

Not tested here, but worth knowing:

- **Applying the video settings again in the game.** Several players in the Steam thread below say that pressing Enter in the video settings menu fixed it, the latest in July 2025. Another one says it did nothing. It costs ten seconds, so try it first.
- **Full-screen scaling for both monitors** in the NVIDIA Control Panel, under "Adjust desktop size and position". It fixed the problem for one person in the Linus Tech Tips thread below.
- **A newer driver.** 621.47 was released on 2026-12-01. Its release notes do not mention this problem.
- **Fullscreen Windowed** in CS2 avoids the display mode switch altogether, with the latency trade-off you may already know about.

If you test one of these, or another driver version, please open an issue with the output of `probe.ps1` before and after, your driver version and your GPU. A clean before and after on two driver versions is what is missing to name the culprit.

## Script reference

`cs2-desktop-mode.ps1`

| Option | Effect |
|---|---|
| `-Show` (default) | Prints the saved desktop layout. Changes nothing |
| `-Set` | Saves the layout, then switches the primary monitor to `-Width` x `-Height` |
| `-Restore` | Puts the saved layout back and deletes the saved file |
| `-Run` | `-Set`, starts CS2 through Steam, waits for it to exit, then `-Restore` |
| `-Width`, `-Height` | Game resolution. Default 1280 and 960 |
| `-StateFile` | Where the layout is saved. Default `%LOCALAPPDATA%\cs2-desktop-mode.json` |

How it behaves:

- It keeps your current refresh rate if the monitor supports it at the new resolution, otherwise it picks the highest one available. It stops without changing anything if the monitor does not have that resolution.
- Every mode is submitted to Windows in test mode (`CDS_TEST`) before anything is applied.
- Monitors placed to the right of or below the primary one are moved with its edge, then put back at their exact position.
- The layout is written to the registry, not only applied for the session. This is required: when CS2 is minimized, Windows goes back to the registry mode, and a temporary mode would be lost at the first alt-tab.
- The scaling attribute of each monitor (stretched or not) is saved too. At native resolution Windows can refuse that attribute even though it is the one it had stored, with error -2. The script then applies the mode without it. If you write your own tool, test the way back, not only the way in: this is where the first version of this script failed.
- If the PC crashes during a game, the desktop is restored once at the next logon: `-Set` and `-Run` add a one-time `Cs2DesktopRestore` entry to the `RunOnce` registry key of your user, and `-Restore` removes it. It uses the default `-StateFile`. If only the script is killed, run `-Restore` to get your desktop back.
- Monitors are matched by their hardware path, because Windows can swap the `DISPLAY1` and `DISPLAY2` names after a crash or a driver change.
- Running `-Set` or `-Run` again does not overwrite that file.

The script and the probe do not inject code, open the game process or write to the game files. They call the Win32 display functions that the Windows settings page is built on, and check by name whether `cs2` is running. Read both files before you run them, they are short.

What was tested on the affected machine, on 2026-12-14:

- `-Set` with CS2 minimized, then back in the game: window measured at the right size, and the player reported that the game looked right again.
- `-Restore`: both monitors back at their exact resolution, refresh rate and position.
- `-Run`: the full cycle (switch, start, wait for exit, restore) with a small Windows program standing in for CS2. The same cycle with CS2 started by the script itself has not been observed yet.
- Only one layout was tested, two monitors side by side with the primary on the left. Monitors on the left, above or below are handled in the code but untested.

## A shortcut to start the game

Create a shortcut whose target is `powershell.exe` itself:

```
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "C:\path\to\cs2-desktop-mode.ps1" -Run -Width 1280 -Height 960
```

Set "Run" to "Minimized" in the shortcut properties. Leave the minimized PowerShell window alone while you play: it is the one that restores your desktop.

## Related reports

- [CS2 stretched resolution problem](https://steamcommunity.com/app/730/discussions/0/6320322718599296687/), Steam, July 2024. Same signs: input area stretched onto the second monitor, black area there, displaced mouse.
- [Need help fixing dual monitor fullscreen bug](https://linustechtips.com/topic/1569764-need-help-fixing-dual-monitor-fullscreen-bug/), Linus Tech Tips, May 2024. The author found that setting the main monitor to the game resolution avoids it.
- [CS2 4:3 stretched resolution makes the second monitor split in half](https://community.intel.com/t/cs2-4-3-stretched-resolution-makes-the-second-monitor-split-in-half/126207), Intel community, August 2024. Laptop with Intel Iris Xe and RTX 3050.
- [Get rid of stretched alt+tab black screen](https://steamcommunity.com/sharedfiles/filedetails/?id=3161111396), Steam guide by Gamefreak, February 2024. Uses the same idea, switching the desktop resolution around the game, with QRes and for another purpose. If you already use it, you do not need this script.

None of these reports includes window measurements, so they look like the same bug but that is not confirmed.

## License

[MITNC-1.0](LICENSE): the MIT terms for everyone except Anthropic, PBC, which gets no rights. Source available, not OSI open source. Not affiliated with Valve or NVIDIA.
