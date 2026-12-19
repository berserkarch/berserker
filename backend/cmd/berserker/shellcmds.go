package main

import (
	"encoding/json"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"sort"
	"strconv"
	"strings"
)

// Commands for keybinds and scripts that reach the running shell through
// Quickshell's IPC (`qs ipc call <target> <function> ...`): brightness with
// the OSD, wallpaper and presets.

// qsIpcOut calls a shell IPC function and returns what it printed. qs
// exits 0 when the shell has no such target or function (an older shell
// still running after an update) and only says so: that is an error here.
func qsIpcOut(call ...string) (string, error) {
	args := append([]string{"ipc", "-p", shellDir(), "call"}, call...)
	raw, err := exec.Command(qsBinary(), args...).CombinedOutput()
	out := strings.TrimSpace(string(raw))
	if err != nil {
		if out == "" {
			out = err.Error()
		}
		return "", fmt.Errorf("Berserker isn't running (%s)", out)
	}
	return out, ipcError(out)
}

// ipcError recognises qs's own messages about a call it couldn't make.
func ipcError(out string) error {
	first, _, _ := strings.Cut(out, "\n")
	switch {
	case first == "Target not found.", first == "Function not found.":
		return fmt.Errorf("the running shell doesn't have this command; restart it with 'berserker reload'")
	case strings.HasPrefix(first, "Too few arguments"), strings.HasPrefix(first, "Too many arguments"):
		return fmt.Errorf("the running shell expects other arguments: %s", first)
	}
	return nil
}

// ---- brightness ----

type brightnessCmd struct {
	op      string // "set", "adjust", "save", "restore"
	value   float64
	monitor string
	save    bool
}

// parseBrightness reads `brightness <0-100>|+N|-N [monitor] [-s]`,
// `brightness -s` and `brightness -r`. Values become 0..1, as the shell's
// brightness IPC takes them.
func parseBrightness(args []string) (brightnessCmd, error) {
	usage := fmt.Errorf("usage: berserker brightness <0-100>|+N|-N [monitor] [-s] | -s | -r")
	if len(args) == 0 {
		return brightnessCmd{}, usage
	}
	first := args[0]
	switch first {
	case "-s", "--save":
		return brightnessCmd{op: "save"}, nil
	case "-r", "--restore":
		return brightnessCmd{op: "restore"}, nil
	}
	c := brightnessCmd{op: "set"}
	num := first
	if strings.HasPrefix(first, "+") || strings.HasPrefix(first, "-") {
		c.op = "adjust"
		num = first[1:]
	}
	n, err := strconv.Atoi(num)
	if err != nil || num == "" || n < 0 || n > 100 {
		return brightnessCmd{}, usage
	}
	c.value = float64(n) / 100
	if strings.HasPrefix(first, "-") {
		c.value = -c.value
	}
	for _, a := range args[1:] {
		switch {
		case a == "-s" || a == "--save":
			c.save = true
		case strings.HasPrefix(a, "-"):
			return brightnessCmd{}, usage
		case c.monitor == "":
			c.monitor = a
		default:
			return brightnessCmd{}, usage
		}
	}
	return c, nil
}

// runBrightness changes brightness through the shell, so the OSD shows it
// and DDC monitors follow; save and restore use brightnessctl's own
// saved state (backlights).
func runBrightness(args []string) int {
	c, err := parseBrightness(args)
	if err != nil {
		fmt.Fprintln(os.Stderr, "Error:", err)
		return 2
	}
	brightnessctl := func(argv ...string) int {
		if err := exec.Command("brightnessctl", append([]string{"-q"}, argv...)...).Run(); err != nil {
			fmt.Fprintln(os.Stderr, "Error: brightnessctl:", err)
			return 1
		}
		return 0
	}
	switch c.op {
	case "save":
		return brightnessctl("-s", "set", "+0%")
	case "restore":
		if code := brightnessctl("-r"); code != 0 {
			return code
		}
		_, _ = qsIpcOut("brightness", "pull", "")
		return 0
	}
	if c.save {
		if code := brightnessctl("-s", "set", "+0%"); code != 0 {
			return code
		}
	}
	if _, err := qsIpcOut("brightness", c.op, strconv.FormatFloat(c.value, 'f', -1, 64), c.monitor); err != nil {
		fmt.Fprintln(os.Stderr, "Error:", err)
		return 1
	}
	return 0
}

// ---- wallpaper ----

// matugenSchemes are the schemes the Wallpapers tab offers.
var matugenSchemes = []string{
	"scheme-content", "scheme-expressive", "scheme-fidelity", "scheme-fruit-salad",
	"scheme-monochrome", "scheme-neutral", "scheme-rainbow", "scheme-tonal-spot",
}

// parseWallpaper reads `wallpaper <file> [-scheme <s>] [-oled] [-monitor <name>]` into
// the JSON payload of the shell's wallpaper.set.
func parseWallpaper(args []string) (map[string]any, error) {
	usage := fmt.Errorf("usage: berserker wallpaper <file> [-scheme <scheme>] [-oled] [-monitor <name>]")
	p := map[string]any{}
	for i := 0; i < len(args); i++ {
		a := args[i]
		switch a {
		case "-scheme", "--scheme":
			if i+1 >= len(args) {
				return nil, usage
			}
			i++
			if !contains(matugenSchemes, args[i]) {
				return nil, fmt.Errorf("unknown scheme %q; available: %s", args[i], strings.Join(matugenSchemes, ", "))
			}
			p["scheme"] = args[i]
		case "-oled", "--oled":
			p["oled"] = true
		case "-monitor", "--monitor":
			if i+1 >= len(args) || args[i+1] == "" {
				return nil, usage
			}
			i++
			p["monitor"] = args[i]
		default:
			if strings.HasPrefix(a, "-") {
				return nil, fmt.Errorf("unknown flag %s", a)
			}
			if _, ok := p["path"]; ok {
				return nil, fmt.Errorf("more than one wallpaper given (%s and %s)", p["path"], a)
			}
			p["path"] = a
		}
	}
	if _, ok := p["path"]; !ok {
		return nil, usage
	}
	return p, nil
}

func runWallpaper(args []string) int {
	p, err := parseWallpaper(args)
	if err != nil {
		fmt.Fprintln(os.Stderr, "Error:", err)
		return 2
	}
	abs, err := filepath.Abs(expandTilde(p["path"].(string)))
	if err != nil || !fileExists(abs) {
		fmt.Fprintf(os.Stderr, "Error: wallpaper not found: %s\n", p["path"])
		return 1
	}
	p["path"] = abs
	payload, _ := json.Marshal(p)
	out, err := qsIpcOut("wallpaper", "set", string(payload))
	if err != nil {
		fmt.Fprintln(os.Stderr, "Error:", err)
		return 1
	}
	if out != "ok" {
		fmt.Fprintln(os.Stderr, "Error:", strings.TrimPrefix(out, "error: "))
		return 1
	}
	fmt.Printf("Wallpaper set: %s\n", abs)
	return 0
}

// ---- presets ----

type presetEntry struct {
	Name     string `json:"name"`
	Official bool   `json:"official"`
	Author   string `json:"author"`
}

// formatPresets prints official presets, then the user's, by name.
func formatPresets(list []presetEntry) string {
	if len(list) == 0 {
		return "No presets found.\n"
	}
	width := 0
	for _, p := range list {
		width = max(width, len(p.Name))
	}
	var b strings.Builder
	for _, official := range []bool{true, false} {
		var group []presetEntry
		for _, p := range list {
			if p.Official == official {
				group = append(group, p)
			}
		}
		if len(group) == 0 {
			continue
		}
		sort.SliceStable(group, func(i, j int) bool { return strings.ToLower(group[i].Name) < strings.ToLower(group[j].Name) })
		if official {
			b.WriteString("Official presets:\n")
		} else {
			b.WriteString("User presets:\n")
		}
		for _, p := range group {
			author := ""
			if p.Author != "" && p.Author != "Unknown" {
				author = " - " + p.Author
			}
			fmt.Fprintf(&b, "  %-*s%s\n", width, p.Name, author)
		}
	}
	return b.String()
}

func runPreset(args []string) int {
	if len(args) == 0 || args[0] == "-l" || args[0] == "--list" {
		out, err := qsIpcOut("preset", "list")
		if err != nil {
			fmt.Fprintln(os.Stderr, "Error:", err)
			return 1
		}
		var list []presetEntry
		if err := json.Unmarshal([]byte(out), &list); err != nil {
			fmt.Fprintln(os.Stderr, "Error: reading the preset list:", err)
			return 1
		}
		fmt.Print(formatPresets(list))
		return 0
	}
	if strings.HasPrefix(args[0], "-") {
		fmt.Fprintln(os.Stderr, "Usage: berserker preset [-l] [\"Preset Name\"]")
		return 2
	}
	name := strings.Join(args, " ")
	out, err := qsIpcOut("preset", "load", name)
	if err != nil {
		fmt.Fprintln(os.Stderr, "Error:", err)
		return 1
	}
	if out != "ok" {
		fmt.Fprintln(os.Stderr, "Error:", strings.TrimPrefix(out, "error: "))
		return 1
	}
	fmt.Printf("Preset applied: %s\n", name)
	return 0
}

func contains(list []string, v string) bool {
	for _, x := range list {
		if x == v {
			return true
		}
	}
	return false
}
