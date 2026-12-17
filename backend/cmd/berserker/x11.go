package main

import (
	"fmt"
	"os"
	"os/exec"
	"syscall"
)

// On X11 (i3 and other window managers) Berserker is Quickshell alone: the
// daemon, berserkerctl and wl-paste are Wayland-only, and the shell answers its own
// calls (LocalBackend.qml). So `berserker` starts Quickshell directly and the
// UI commands go through Quickshell's IPC.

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

func qsBinary() string {
	if bin := os.Getenv("BERSERKER_QS"); bin != "" {
		return bin
	}
	return "qs"
}

// execQs replaces this process with `qs <args...>`.
func execQs(args ...string) {
	bin, err := exec.LookPath(qsBinary())
	if err != nil {
		fmt.Fprintln(os.Stderr, "Error: Quickshell (qs) not found:", err)
		os.Exit(1)
	}
	if err := syscall.Exec(bin, append([]string{bin}, args...), os.Environ()); err != nil {
		fmt.Fprintln(os.Stderr, "Error:", err)
		os.Exit(1)
	}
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

// runX11 handles a command on X11. It returns false for commands that have
// no X11 form, so main can fall through to the usual handling.
func runX11(args []string) bool {
	dir := shellDir()
	if len(args) == 0 {
		execQs("-p", dir)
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
	case "screen":
		state := "on"
		if arg(1) == "off" {
			state = "off"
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
