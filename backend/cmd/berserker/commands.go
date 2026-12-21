package main

import (
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
)

// Berserker writes its binds (and on Hyprland its look) to a file of its
// own in ~/.config/berserker; the window manager's config has to load it.
// `berserker install <wm>` adds that line under a "Berserker" comment,
// `berserker remove <wm>` takes both out again. ShellKeybinds.qml looks
// for the same file name to tell whether the binds are loaded.

// wmTarget is one window manager's config and the line that loads
// Berserker's file from it.
type wmTarget struct {
	name     string
	config   string // the window manager's config file
	marker   string // comment line above the include
	include  string // the line that loads Berserker's file
	ours     string // a line naming this is already an include of our file
	alsoRead []string
}

func configHome() string {
	if dir := os.Getenv("XDG_CONFIG_HOME"); dir != "" {
		return dir
	}
	return filepath.Join(os.Getenv("HOME"), ".config")
}

// editionHyprlandInit is the Hyprland edition's own config, which may load
// Berserker's file for every user.
const editionHyprlandInit = "/usr/share/berserkarch/configs/hyprland/berserk/init.lua"

func wmTargetFor(name string) (wmTarget, bool) {
	cfg := configHome()
	switch name {
	case "i3":
		file := filepath.Join(cfg, "berserker", "i3-binds.conf")
		return wmTarget{
			name:    "i3",
			config:  filepath.Join(cfg, "i3", "config"),
			marker:  "# Berserker",
			include: "include " + file,
			ours:    "berserker/i3-binds.conf",
		}, true
	case "hyprland":
		file := filepath.Join(cfg, "berserker", "hyprland.lua")
		return wmTarget{
			name:     "Hyprland",
			config:   filepath.Join(cfg, "hypr", "hyprland.lua"),
			marker:   "-- Berserker",
			include:  fmt.Sprintf("pcall(dofile, %q)", file),
			ours:     "berserker/hyprland.lua",
			alsoRead: []string{editionHyprlandInit},
		}, true
	}
	return wmTarget{}, false
}

// hasInclude reports whether a config loads our file: a line, not a
// comment, that names it.
func hasInclude(content, ours, commentPrefix string) bool {
	for _, line := range strings.Split(content, "\n") {
		t := strings.TrimSpace(line)
		if strings.HasPrefix(t, commentPrefix) {
			continue
		}
		if strings.Contains(t, ours) {
			return true
		}
	}
	return false
}

// withInclude returns content with the marker and include appended.
func withInclude(content string, t wmTarget) string {
	block := t.marker + "\n" + t.include + "\n"
	if content == "" {
		return block
	}
	if !strings.HasSuffix(content, "\n") {
		content += "\n"
	}
	return content + "\n" + block
}

// withoutInclude returns content without our marker and include lines, and
// without the blank line that came before the marker.
func withoutInclude(content string, t wmTarget) (string, bool) {
	lines := strings.Split(content, "\n")
	out := make([]string, 0, len(lines))
	removed := false
	for _, line := range lines {
		trimmed := strings.TrimSpace(line)
		if trimmed == t.marker || trimmed == t.include {
			removed = true
			if trimmed == t.marker && len(out) > 0 && strings.TrimSpace(out[len(out)-1]) == "" {
				out = out[:len(out)-1]
			}
			continue
		}
		out = append(out, line)
	}
	return strings.Join(out, "\n"), removed
}

func commentPrefix(t wmTarget) string {
	if strings.HasPrefix(t.marker, "--") {
		return "--"
	}
	return "#"
}

// wmName is the window manager an install or remove is for: the one named,
// or with none, the one this session runs (Hyprland, XFCE, or i3 on other
// X11 sessions).
func wmName(arg string, hyprland, xfce, x11 bool) string {
	if arg != "" {
		return arg
	}
	if hyprland {
		return "hyprland"
	}
	if xfce {
		return "xfce"
	}
	if x11 {
		return "i3"
	}
	return ""
}

func sessionWM(args []string) string {
	return wmName(firstArg(args), isHyprlandSession(), isXfceSession(), isX11Session())
}

func runInstall(args []string) int {
	wm := sessionWM(args)
	if wm == "xfce" {
		return runXfceInstall()
	}
	t, ok := wmTargetFor(wm)
	if !ok {
		fmt.Fprintln(os.Stderr, "Usage: berserker install [i3|hyprland|xfce] (default: this session's)")
		return 2
	}
	if t.name == "Hyprland" && !fileExists(t.config) && fileExists(filepath.Join(filepath.Dir(t.config), "hyprland.conf")) {
		fmt.Fprintf(os.Stderr, "Error: %s uses hyprland.conf; Berserker's binds need Hyprland's Lua config (hyprland.lua).\n", t.name)
		return 1
	}
	data, err := os.ReadFile(t.config)
	if err != nil && !os.IsNotExist(err) {
		fmt.Fprintln(os.Stderr, "Error:", err)
		return 1
	}
	content := string(data)
	if hasInclude(content, t.ours, commentPrefix(t)) {
		fmt.Printf("%s already loads Berserker's binds.\n", t.config)
		return 0
	}
	for _, other := range t.alsoRead {
		if extra, err := os.ReadFile(other); err == nil && hasInclude(string(extra), t.ours, commentPrefix(t)) {
			fmt.Printf("%s already loads Berserker's binds.\n", other)
			return 0
		}
	}
	if err := os.MkdirAll(filepath.Dir(t.config), 0o755); err != nil {
		fmt.Fprintln(os.Stderr, "Error:", err)
		return 1
	}
	if err := os.WriteFile(t.config, []byte(withInclude(content, t)), 0o644); err != nil {
		fmt.Fprintln(os.Stderr, "Error:", err)
		return 1
	}
	fmt.Printf("Added Berserker's binds to %s; they apply when %s reloads.\n", t.config, t.name)
	return 0
}

func runRemove(args []string) int {
	wm := sessionWM(args)
	if wm == "xfce" {
		return runXfceRemove()
	}
	t, ok := wmTargetFor(wm)
	if !ok {
		fmt.Fprintln(os.Stderr, "Usage: berserker remove [i3|hyprland|xfce] (default: this session's)")
		return 2
	}
	data, err := os.ReadFile(t.config)
	if err != nil {
		if os.IsNotExist(err) {
			fmt.Printf("%s doesn't exist; nothing to remove.\n", t.config)
			return 0
		}
		fmt.Fprintln(os.Stderr, "Error:", err)
		return 1
	}
	out, removed := withoutInclude(string(data), t)
	if !removed {
		fmt.Printf("%s has no Berserker line.\n", t.config)
		return 0
	}
	if err := os.WriteFile(t.config, []byte(out), 0o644); err != nil {
		fmt.Fprintln(os.Stderr, "Error:", err)
		return 1
	}
	fmt.Printf("Removed Berserker's binds from %s.\n", t.config)
	return 0
}

func firstArg(args []string) string {
	if len(args) > 0 {
		return args[0]
	}
	return ""
}

// doSuspend suspends through systemd-logind.
func doSuspend() int {
	for _, argv := range [][]string{{"systemctl", "suspend"}, {"loginctl", "suspend"}} {
		if _, err := exec.LookPath(argv[0]); err != nil {
			continue
		}
		if err := exec.Command(argv[0], argv[1:]...).Run(); err != nil {
			fmt.Fprintln(os.Stderr, "Error:", err)
			return 1
		}
		return 0
	}
	fmt.Fprintln(os.Stderr, "Error: neither systemctl nor loginctl was found")
	return 1
}
