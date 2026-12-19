package main

import (
	"fmt"
	"os"
	"path/filepath"
	"strings"
)

var version = "dev"

// Berserker is Quickshell plus existing tools: on X11 (i3 and other window
// managers) and on Hyprland the shell answers its own calls
// (LocalBackend.qml). This binary starts it once, forwards the UI commands
// through Quickshell's IPC and wraps a few tools for keybinds and scripts.
func main() {
	args := os.Args[1:]

	if len(args) >= 1 {
		switch args[0] {
		case "version", "-v", "--version":
			fmt.Printf("Berserker %s\n", readVersion())
			return
		case "help", "--help", "-h":
			showHelp()
			return
		case "install":
			os.Exit(runInstall(args[1:]))
		case "remove":
			os.Exit(runRemove(args[1:]))
		case "suspend":
			os.Exit(doSuspend())
		// Helpers of the shell-drawn wallpaper and desktop icons; they work
		// in any session.
		case "lockwall":
			os.Exit(runLockWall(args[1:]))
		case "thumbs":
			os.Exit(runThumbs(args[1:], 140, true))
		case "dthumbs":
			os.Exit(runThumbs(args[1:], 64, false))
		}
	}

	if !isStandaloneSession() {
		fmt.Fprintln(os.Stderr, "Error: Berserker runs in an X11 session or on Hyprland; this session is neither.")
		os.Exit(1)
	}
	if runStandalone(args) {
		return
	}
	fmt.Printf("Error: Unknown command '%s'\n", args[0])
	showHelp()
	os.Exit(1)
}

func readVersion() string {
	if exe, err := os.Executable(); err == nil {
		repo := filepath.Dir(filepath.Dir(exe))
		if data, err := os.ReadFile(filepath.Join(repo, "version")); err == nil {
			return strings.TrimSpace(string(data))
		}
	}
	return version
}

func shellDir() string {
	if dir := FindShellSource(); dir != "" {
		return dir
	}
	return filepath.Join(os.Getenv("HOME"), ".local/src/berserker")
}

func showHelp() {
	fmt.Print(`Berserker - the desktop shell of Berserk Arch (X11 and Hyprland)

Usage: berserker [COMMAND]

Commands:
    (none)                           Launch Berserker (once; a second launch exits)
    lock                             Lock the screen
    run <command>                    Send a UI command to the shell
    toggle <command>                 Toggle a shell feature (e.g. bar)
    reload                           Restart Berserker
    quit                             Stop Berserker
    screen [on|off]                  Turn the screens on or off
    suspend                          Suspend the system
    brightness <percent> [monitor]   Set brightness (0-100), with the OSD
    brightness +/-<delta> [monitor]  Adjust brightness relatively
    brightness -s                    Save the current brightness (brightnessctl)
    brightness -r                    Restore the saved brightness
    wallpaper <file>                 Set the wallpaper
        -scheme <name>               Take the colours from it with this matugen scheme
        -oled                        OLED mode for this wallpaper
        -tint                        Tint for this wallpaper
    preset [-l|"Name"]               List or apply a preset
    install <i3|hyprland>            Add Berserker's binds file to the window manager's config
    remove <i3|hyprland>             Take it out again
    lockwall <wallpaper> <data>      Extract a lockscreen frame from a video or GIF
    thumbs <config> <cache> [fall]   Generate wallpaper thumbnails (140x140)
    dthumbs <dir> <cache>            Generate desktop thumbnails (64x64)
    help                             Show this help message
    version, -v, --version           Show the Berserker version
`)
}

func fileExists(path string) bool {
	_, err := os.Stat(path)
	return err == nil
}
