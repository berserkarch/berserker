.pragma library

var data = {
    "position": "bottom",
    // X11 has no session-lock protocol: Berserker runs this locker instead.
    // Empty = built-in i3lock-color locker themed with the current palette.
    // A custom command must block until the session is unlocked
    // (e.g. i3lock --nofork).
    "x11Command": ""
}
