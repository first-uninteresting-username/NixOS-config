# Keybinds

## Window management

| Keybind             | Action                   |
| ------------------- | ------------------------ |
| Alt + Tab           | Disabled                 |
| Super + Tab         | Switch applications      |
| Super + 1-4         | Switch workspace         |
| Super + Shift + 1-4 | Move window to workspace |
| Super + d           | Show desktop             |
| Super + q           | Close window             |
| Super + g           | Minimize window          |
| Super + f           | Maximize window          |
| Super               | Open workspace overview  |
| Super + Scroll      | Change workspace         |

## Applications

| Keybind        | Action            |
| -------------- | ----------------- |
| Super + Return | Terminal          |
| Super + e      | File manager      |
| Super + Space  | Hexecute launcher |
| Super + b      | Clipboard history |
| Shift + Print  | Screenshot        |
| Super + p      | Lock screen       |

## Input

- Caps Lock is swapped with Escape
- Natural scrolling is used for both mouse and touchpad

## driftwm

The driftwm session on armin and victim has no workspaces and no minimizing. The keys above do
the nearest thing there, and these keys differ or are new. On victim, the screenshot key is
Shift + Page Up:

| Keybind                               | Action                                             |
| ------------------------------------- | -------------------------------------------------- |
| Super                                 | Show all windows, and back                         |
| Super + Tab                           | Go through the windows, the last used first        |
| Super + d                             | Go to the middle of the canvas, and back           |
| Super + g                             | Suspend window (closes the app, leaves a stand-in) |
| Super + Shift + g                     | Fill the free space around the window              |
| Super + Shift + f                     | Fullscreen                                         |
| Super + 1-4                           | Go to bookmark                                     |
| Super + Shift + 1-4                   | Move window to bookmark                            |
| Super + Ctrl + 1-4                    | Save the view as bookmark                          |
| Super + arrows or hjkl                | Focus the nearest window                           |
| Super + Shift + arrows or hjkl        | Move window to the next snap spot                  |
| Super + Ctrl + arrows or hjkl         | Resize window to the next snap spot                |
| Super + Ctrl + Shift + arrows or hjkl | Move the view                                      |
| Super + c                             | Center window                                      |
| Super + x                             | Center the window under the pointer                |
| Super + t                             | Pin window to the screen                           |
| Super + Shift + w                     | Show the windows snapped to this one, and back     |
| Super + = / - / 0                     | Zoom in / out / to 100%                            |
| Super + Space                         | Noctalia launcher                                  |
| Super + Shift + Space                 | Hexecute launcher                                  |
| Super + s                             | Control center                                     |
| Super + Escape                        | Session menu                                       |
| Super + Ctrl + Shift + q              | Quit driftwm without asking                        |

Super + left drag moves a window, Super + right drag resizes it, and Alt + left drag moves the
view. On the touchpad, three fingers move the view and pinch to zoom, and four fingers swipe to
the next window, pinch in to show all windows, and pinch out to go to the middle.

## XFCE

XFCE hosts use the same bindings with Ctrl + Shift in place of Super, and Alt in place of
the extra Shift. The launcher is rofi:

| Keybind                | Action                 |
| ---------------------- | ---------------------- |
| Ctrl + Shift + Space   | Rofi launcher (apps)   |
| Ctrl + Shift + .       | Rofi emoji picker      |
| Ctrl + Shift + Alt + v | Rofi clipboard history |

Inside rofi, Tab and Shift + Tab switch between the Apps, Windows, Files, Calc, Emoji,
Clipboard, and Session tabs. Up/Down or Ctrl + j/k move through results. Enter in Calc
copies the result, and Session asks for confirmation before logging out or rebooting.
