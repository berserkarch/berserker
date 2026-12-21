package main

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func TestParseBrightness(t *testing.T) {
	cases := []struct {
		args []string
		want brightnessCmd
		bad  bool
	}{
		{args: []string{"40"}, want: brightnessCmd{op: "set", value: 0.4}},
		{args: []string{"100", "eDP-1"}, want: brightnessCmd{op: "set", value: 1, monitor: "eDP-1"}},
		{args: []string{"30", "-s"}, want: brightnessCmd{op: "set", value: 0.3, save: true}},
		{args: []string{"30", "HDMI-A-1", "--save"}, want: brightnessCmd{op: "set", value: 0.3, monitor: "HDMI-A-1", save: true}},
		{args: []string{"+5"}, want: brightnessCmd{op: "adjust", value: 0.05}},
		{args: []string{"-10", "eDP-1"}, want: brightnessCmd{op: "adjust", value: -0.1, monitor: "eDP-1"}},
		{args: []string{"-s"}, want: brightnessCmd{op: "save"}},
		{args: []string{"-r"}, want: brightnessCmd{op: "restore"}},
		{args: nil, bad: true},
		{args: []string{"101"}, bad: true},
		{args: []string{"abc"}, bad: true},
		{args: []string{"+"}, bad: true},
		{args: []string{"50", "a", "b"}, bad: true},
		{args: []string{"50", "-x"}, bad: true},
	}
	for _, c := range cases {
		got, err := parseBrightness(c.args)
		if c.bad {
			if err == nil {
				t.Errorf("parseBrightness(%q) = %+v, want an error", c.args, got)
			}
			continue
		}
		if err != nil || got != c.want {
			t.Errorf("parseBrightness(%q) = %+v, %v; want %+v", c.args, got, err, c.want)
		}
	}
}

func TestParseWallpaper(t *testing.T) {
	p, err := parseWallpaper([]string{"~/a.png", "-scheme", "scheme-rainbow", "-oled"})
	if err != nil {
		t.Fatal(err)
	}
	if p["path"] != "~/a.png" || p["scheme"] != "scheme-rainbow" || p["oled"] != true || len(p) != 3 {
		t.Fatalf("payload = %v", p)
	}
	p, err = parseWallpaper([]string{"b.gif", "-monitor", "DP-2"})
	if err != nil || p["path"] != "b.gif" || p["monitor"] != "DP-2" || len(p) != 2 {
		t.Fatalf("monitor payload = %v, %v", p, err)
	}
	for _, bad := range [][]string{nil, {"-oled"}, {"a.png", "-monitor"}, {"a.png", "b.png"}, {"a.png", "-scheme"}, {"a.png", "-scheme", "nope"}, {"a.png", "-x"}, {"a.png", "-tint"}} {
		if p, err := parseWallpaper(bad); err == nil {
			t.Errorf("parseWallpaper(%q) = %v, want an error", bad, p)
		}
	}
}

func TestFormatPresets(t *testing.T) {
	got := formatPresets([]presetEntry{
		{Name: "zeta", Official: false, Author: "User"},
		{Name: "Liquid Glass", Official: true, Author: "Unknown"},
		{Name: "Berserker Default", Official: true},
	})
	want := "Official presets:\n" +
		"  Berserker Default\n" +
		"  Liquid Glass     \n" +
		"User presets:\n" +
		"  zeta              - User\n"
	if got != want {
		t.Fatalf("formatPresets:\n%q\nwant\n%q", got, want)
	}
	if formatPresets(nil) != "No presets found.\n" {
		t.Fatal("empty list")
	}
}

func TestIncludeEdits(t *testing.T) {
	t.Setenv("XDG_CONFIG_HOME", "/cfg")
	hypr, _ := wmTargetFor("hyprland")
	if hypr.include != `pcall(dofile, "/cfg/berserker/hyprland.lua")` {
		t.Fatalf("hyprland include = %s", hypr.include)
	}
	i3, _ := wmTargetFor("i3")
	if i3.include != "include /cfg/berserker/i3-binds.conf" || i3.config != "/cfg/i3/config" {
		t.Fatalf("i3 target = %+v", i3)
	}
	if _, ok := wmTargetFor("niri"); ok {
		t.Fatal("niri is not a target")
	}

	for _, tc := range []struct {
		t    wmTarget
		orig string
	}{
		{hypr, "require(\"berserk\")\n"},
		{hypr, "require(\"berserk\")"},
		{i3, ""},
		{i3, "set $mod Mod4\n\nbindsym $mod+Return exec kitty\n"},
	} {
		added := withInclude(tc.orig, tc.t)
		if !hasInclude(added, tc.t.ours, commentPrefix(tc.t)) {
			t.Errorf("%s: include missing after withInclude:\n%s", tc.t.name, added)
		}
		removed, ok := withoutInclude(added, tc.t)
		if !ok {
			t.Errorf("%s: withoutInclude found nothing", tc.t.name)
		}
		want := tc.orig
		if want != "" && !strings.HasSuffix(want, "\n") {
			want += "\n"
		}
		if removed != want {
			t.Errorf("%s: round trip = %q, want %q", tc.t.name, removed, want)
		}
	}

	// A commented-out include doesn't count; the edition's own line does.
	if hasInclude("-- pcall(dofile, \"/x/berserker/hyprland.lua\")\n", hypr.ours, "--") {
		t.Error("commented include counted")
	}
	if !hasInclude(`pcall(dofile, os.getenv("HOME") .. "/.config/berserker/hyprland.lua")`, hypr.ours, "--") {
		t.Error("the edition's include form not recognised")
	}
}

func TestInstallRemove(t *testing.T) {
	dir := t.TempDir()
	t.Setenv("XDG_CONFIG_HOME", dir)
	conf := filepath.Join(dir, "i3", "config")

	if code := runInstall([]string{"i3"}); code != 0 {
		t.Fatalf("install into a missing config: exit %d", code)
	}
	data, _ := os.ReadFile(conf)
	if string(data) != "# Berserker\ninclude "+filepath.Join(dir, "berserker", "i3-binds.conf")+"\n" {
		t.Fatalf("new config = %q", data)
	}
	if code := runInstall([]string{"i3"}); code != 0 {
		t.Fatal("second install failed")
	}
	again, _ := os.ReadFile(conf)
	if string(again) != string(data) {
		t.Fatal("second install changed the config")
	}
	if code := runRemove([]string{"i3"}); code != 0 {
		t.Fatal("remove failed")
	}
	left, _ := os.ReadFile(conf)
	if string(left) != "" {
		t.Fatalf("after remove = %q", left)
	}

	// Hyprland with only the classic config: refused, nothing written.
	os.MkdirAll(filepath.Join(dir, "hypr"), 0o755)
	os.WriteFile(filepath.Join(dir, "hypr", "hyprland.conf"), []byte("monitor=,preferred,auto,1\n"), 0o644)
	if code := runInstall([]string{"hyprland"}); code == 0 {
		t.Fatal("install into a hyprland.conf setup should fail")
	}
	if fileExists(filepath.Join(dir, "hypr", "hyprland.lua")) {
		t.Fatal("hyprland.lua written for a hyprland.conf setup")
	}
	if code := runInstall([]string{"sway"}); code != 2 {
		t.Fatalf("unknown target: exit %d, want 2", code)
	}
}

func TestIpcError(t *testing.T) {
	for _, out := range []string{"Target not found.", "Function not found.", "Too few arguments provided (2 required but 0 were provided.)\nFunction definition: ..."} {
		if ipcError(out) == nil {
			t.Errorf("ipcError(%q) = nil", out)
		}
	}
	for _, out := range []string{"ok", "", `[{"name":"A"}]`} {
		if err := ipcError(out); err != nil {
			t.Errorf("ipcError(%q) = %v", out, err)
		}
	}
}

func TestWMName(t *testing.T) {
	cases := []struct {
		arg                 string
		hyprland, xfce, x11 bool
		want                string
	}{
		{"i3", true, false, false, "i3"},
		{"i3", false, true, true, "i3"},
		{"", true, false, false, "hyprland"},
		{"", false, true, true, "xfce"},
		{"", false, false, true, "i3"},
		{"", false, false, false, ""},
	}
	for _, c := range cases {
		if got := wmName(c.arg, c.hyprland, c.xfce, c.x11); got != c.want {
			t.Errorf("wmName(%q, %v, %v, %v) = %q, want %q", c.arg, c.hyprland, c.xfce, c.x11, got, c.want)
		}
	}
}

func TestDesktopListHas(t *testing.T) {
	cases := []struct {
		list string
		want bool
	}{
		{"XFCE", true},
		{"xfce", true},
		{"X-Generic:XFCE", true},
		{"i3", false},
		{"", false},
		{"XFCEX", false},
	}
	for _, c := range cases {
		if got := desktopListHas(c.list, "XFCE"); got != c.want {
			t.Errorf("desktopListHas(%q) = %v, want %v", c.list, got, c.want)
		}
	}
}
