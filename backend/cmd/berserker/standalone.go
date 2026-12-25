package main

import (
	"encoding/json"
	"fmt"
	"os"
	"os/exec"
	"os/signal"
	"path/filepath"
	"runtime"
	"slices"
	"strings"
	"syscall"
	"time"
)

// On X11 (i3 and other window managers) and on Hyprland, Berserker is
// Quickshell alone: no Go daemon. The shell answers its own calls
// (LocalBackend.qml) and wraps existing tools (Quickshell.Hyprland, grim,
// cliphist, ... on Hyprland; xprop, maim, xclip, ... on X11). So `berserker`
// starts Quickshell directly (once: see launchStandalone) and the UI commands
// go through Quickshell's IPC.

// isStandaloneSession reports whether the shell runs without the daemon:
// an X11 session or a Hyprland session.
func isStandaloneSession() bool {
	return isX11Session() || isHyprlandSession()
}

// isHyprlandSession reports whether this is a Hyprland (Wayland) session.
func isHyprlandSession() bool {
	return os.Getenv("WAYLAND_DISPLAY") != "" && os.Getenv("HYPRLAND_INSTANCE_SIGNATURE") != ""
}

// isX11Session reports whether this is an X11 session without Wayland.
func isX11Session() bool {
	if os.Getenv("WAYLAND_DISPLAY") != "" {
		return false
	}
	if t := os.Getenv("XDG_SESSION_TYPE"); t != "" && t != "x11" {
		return false
	}
	return os.Getenv("DISPLAY") != ""
}

// isXfceSession reports whether this X11 session runs XFCE (xfwm4,
// xfce4-session, ...): XDG_CURRENT_DESKTOP is a colon-separated list.
func isXfceSession() bool {
	if !isX11Session() {
		return false
	}
	return desktopListHas(os.Getenv("XDG_CURRENT_DESKTOP"), "XFCE")
}

// desktopListHas reports whether a colon-separated XDG_CURRENT_DESKTOP
// value names desktop, case ignored.
func desktopListHas(list, desktop string) bool {
	for _, d := range strings.Split(list, ":") {
		if strings.EqualFold(strings.TrimSpace(d), desktop) {
			return true
		}
	}
	return false
}

func qsBinary() string {
	if bin := os.Getenv("BERSERKER_QS"); bin != "" {
		return bin
	}
	return "qs"
}

// runQs runs `qs <args...>` and returns its exit code.
func runQs(args ...string) int {
	cmd := exec.Command(qsBinary(), args...)
	cmd.Stdin, cmd.Stdout, cmd.Stderr = os.Stdin, os.Stdout, os.Stderr
	if err := cmd.Run(); err != nil {
		if exit, ok := err.(*exec.ExitError); ok {
			return exit.ExitCode()
		}
		fmt.Fprintln(os.Stderr, "Error:", err)
		return 1
	}
	return 0
}

func qsIpc(call ...string) int {
	return runQs(append([]string{"ipc", "-p", shellDir(), "call"}, call...)...)
}

// launchStandalone starts the shell unless it is already running. The window
// manager's config decides whether to start it, and can easily do so twice
// (two `exec` lines, or one in an included file); two shells mean two bars
// and two bottom docks, which i3 stacks into a doubled reservation.
//
// `qs -n` alone is not enough: it checks for a running instance before the
// new one registers, so two launches in the same instant both pass. A lock
// held from the check until the new instance shows up in `qs list` closes
// that window. Holding it that long means Quickshell runs as a child that
// this process waits on, rather than replacing it.
func launchStandalone(dir string) {
	lock := acquireLaunchLock(15 * time.Second)
	if pids := runningInstances(dir); len(pids) > 0 {
		lock.Close()
		fmt.Fprintf(os.Stderr, "Berserker is already running (PID %d); use 'berserker reload' to restart it.\n", pids[0])
		os.Exit(0)
	}
	removeOldPreviews()
	os.Exit(superviseQs(dir, lock))
}

// removeOldPreviews deletes the screen grabs that 0.4.0 and older kept on
// disk for the overview on X11. They can show anything that was on screen.
func removeOldPreviews() {
	cache, err := os.UserCacheDir()
	if err != nil {
		return
	}
	if err := os.RemoveAll(filepath.Join(cache, "berserker", "x11-window-previews")); err != nil {
		fmt.Fprintln(os.Stderr, "Warning: old window previews:", err)
	}
}

// launchLockPath is the per-user lock serialising standalone launches.
func launchLockPath() string {
	if runtime := os.Getenv("XDG_RUNTIME_DIR"); runtime != "" {
		return filepath.Join(runtime, "berserker-launch.lock")
	}
	return filepath.Join(os.TempDir(), fmt.Sprintf("berserker-launch-%d.lock", os.Getuid()))
}

// acquireLaunchLock takes the launch lock, waiting up to timeout for another
// launch to finish. It returns nil if the lock can't be had: the launch then
// goes ahead guarded by `qs -n` alone, so a broken lock never stops the shell.
func acquireLaunchLock(timeout time.Duration) *os.File {
	f, err := os.OpenFile(launchLockPath(), os.O_RDWR|os.O_CREATE, 0o600)
	if err != nil {
		fmt.Fprintln(os.Stderr, "Warning: launch lock:", err)
		return nil
	}
	deadline := time.Now().Add(timeout)
	for {
		err := syscall.Flock(int(f.Fd()), syscall.LOCK_EX|syscall.LOCK_NB)
		if err == nil {
			return f
		}
		if err != syscall.EWOULDBLOCK || time.Now().After(deadline) {
			fmt.Fprintln(os.Stderr, "Warning: launch lock:", err)
			f.Close()
			return nil
		}
		time.Sleep(50 * time.Millisecond)
	}
}

type qsInstance struct {
	PID int `json:"pid"`
}

// parseInstances returns the PIDs in `qs list -j` output.
func parseInstances(data []byte) []int {
	var list []qsInstance
	if err := json.Unmarshal(data, &list); err != nil {
		return nil
	}
	pids := make([]int, 0, len(list))
	for _, inst := range list {
		if inst.PID > 0 {
			pids = append(pids, inst.PID)
		}
	}
	return pids
}

// runningInstances returns the PIDs of live Quickshell instances of the
// config in dir. Errors count as none: the launch then relies on `qs -n`.
func runningInstances(dir string) []int {
	out, err := exec.Command(qsBinary(), "list", "-j", "-p", dir).Output()
	if err != nil {
		return nil
	}
	return parseInstances(out)
}

// superviseQs runs `qs -n -p dir`, releases lock once the instance has
// registered, and returns Quickshell's exit status.
func superviseQs(dir string, lock *os.File) int {
	bin, err := exec.LookPath(qsBinary())
	if err != nil {
		fmt.Fprintln(os.Stderr, "Error: Quickshell (qs) not found:", err)
		return 1
	}
	cmd := exec.Command(bin, "-n", "-p", dir)
	cmd.Stdin, cmd.Stdout, cmd.Stderr = os.Stdin, os.Stdout, os.Stderr
	// Take Quickshell down with us if we are killed outright. Pdeathsig
	// fires when the forking thread exits, so keep this goroutine on it.
	runtime.LockOSThread()
	cmd.SysProcAttr = &syscall.SysProcAttr{Pdeathsig: syscall.SIGTERM}

	sigs := make(chan os.Signal, 1)
	signal.Notify(sigs, syscall.SIGINT, syscall.SIGTERM, syscall.SIGHUP)
	if err := cmd.Start(); err != nil {
		lock.Close()
		fmt.Fprintln(os.Stderr, "Error:", err)
		return 1
	}

	exited := make(chan struct{})
	go func() {
		for {
			select {
			case s := <-sigs:
				_ = cmd.Process.Signal(s)
			case <-exited:
				return
			}
		}
	}()
	go func() {
		defer lock.Close()
		deadline := time.Now().Add(15 * time.Second)
		for time.Now().Before(deadline) {
			select {
			case <-exited:
				return
			case <-time.After(100 * time.Millisecond):
			}
			if slices.Contains(runningInstances(dir), cmd.Process.Pid) {
				return
			}
		}
	}()

	err = cmd.Wait()
	close(exited)
	if err == nil {
		return 0
	}
	if exit, ok := err.(*exec.ExitError); ok {
		if ws, ok := exit.Sys().(syscall.WaitStatus); ok && ws.Signaled() {
			return 128 + int(ws.Signal())
		}
		return exit.ExitCode()
	}
	fmt.Fprintln(os.Stderr, "Error:", err)
	return 1
}

// runStandalone handles a command on X11 or Hyprland. It returns false for
// commands that have no standalone form, so main can fall through to the
// usual handling.
func runStandalone(args []string) bool {
	dir := shellDir()
	if len(args) == 0 {
		launchStandalone(dir)
		return true
	}
	arg := func(i int) string {
		if len(args) > i {
			return args[i]
		}
		return ""
	}
	switch args[0] {
	case "run", "toggle":
		if arg(1) == "" {
			fmt.Printf("Error: No command specified for %s\n", args[0])
			os.Exit(1)
		}
		os.Exit(qsIpc("berserker", args[0], arg(1)))
	case "lock":
		os.Exit(qsIpc("lockscreen", "lock"))
	case "reload":
		runQs("kill", "-p", dir)
		os.Exit(runQs("-d", "-p", dir))
	case "quit":
		os.Exit(runQs("kill", "-p", dir))
	case "brightness":
		os.Exit(runBrightness(args[1:]))
	case "wallpaper":
		os.Exit(runWallpaper(args[1:]))
	case "preset":
		os.Exit(runPreset(args[1:]))
	case "screen":
		state := "on"
		if arg(1) == "off" {
			state = "off"
		}
		if isHyprlandSession() {
			if err := hyprlandDispatch("dpms "+state, fmt.Sprintf("hl.dsp.dpms({ action = %q })", state)); err != nil {
				fmt.Fprintln(os.Stderr, "Error:", err)
				os.Exit(1)
			}
			os.Exit(0)
		}
		cmd := exec.Command("xset", "dpms", "force", state)
		if err := cmd.Run(); err != nil {
			fmt.Fprintln(os.Stderr, "Error: xset:", err)
			os.Exit(1)
		}
		os.Exit(0)
	}
	return false
}

// hyprlandDispatch runs a Hyprland dispatcher through hyprctl. Hyprland
// with the Lua config takes `hl.dsp.*` calls, older ones the classic
// dispatcher syntax: try the Lua form first, then the classic one.
func hyprlandDispatch(legacy, lua string) error {
	var last string
	for _, form := range []string{lua, legacy} {
		out, err := exec.Command("hyprctl", "dispatch", form).CombinedOutput()
		last = strings.TrimSpace(string(out))
		if err == nil && last == "ok" {
			return nil
		}
		if err != nil && last == "" {
			last = err.Error()
		}
	}
	return fmt.Errorf("hyprctl dispatch %s: %s", legacy, last)
}
