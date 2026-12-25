package main

import (
	"os"
	"path/filepath"
	"slices"
	"testing"
	"time"
)

func TestParseInstances(t *testing.T) {
	cases := []struct {
		name string
		data string
		want []int
	}{
		{"two instances", `[{"config_path":"/usr/share/berserker/shell.qml","id":"a","pid":729},{"id":"b","pid":735}]`, []int{729, 735}},
		{"none running", `[]`, []int{}},
		{"skips missing pid", `[{"id":"a"},{"id":"b","pid":12}]`, []int{12}},
		{"not json", "Could not open config file", nil},
		{"empty output", "", nil},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			if got := parseInstances([]byte(tc.data)); !slices.Equal(got, tc.want) {
				t.Fatalf("parseInstances(%q) = %v, want %v", tc.data, got, tc.want)
			}
		})
	}
}

func TestLaunchLockIsExclusive(t *testing.T) {
	t.Setenv("XDG_RUNTIME_DIR", t.TempDir())

	first := acquireLaunchLock(time.Second)
	if first == nil {
		t.Fatal("first acquire failed")
	}
	if second := acquireLaunchLock(200 * time.Millisecond); second != nil {
		second.Close()
		t.Fatal("second acquire succeeded while the lock was held")
	}

	first.Close()
	third := acquireLaunchLock(time.Second)
	if third == nil {
		t.Fatal("acquire failed after the lock was released")
	}
	third.Close()
}

func TestStandaloneSessionDetection(t *testing.T) {
	cases := []struct {
		name                           string
		wayland, hypr, display, xdgTyp string
		x11, hyprland, standalone      bool
	}{
		{"i3 on X11", "", "", ":0", "x11", true, false, true},
		{"X11 without session type", "", "", ":0", "", true, false, true},
		{"Hyprland", "wayland-1", "abc_123", ":1", "wayland", false, true, true},
		{"other Wayland compositor", "wayland-1", "", ":1", "wayland", false, false, false},
		{"stale Hyprland signature outside Wayland", "", "abc_123", ":0", "x11", true, false, true},
		{"no display at all", "", "", "", "tty", false, false, false},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			t.Setenv("WAYLAND_DISPLAY", tc.wayland)
			t.Setenv("HYPRLAND_INSTANCE_SIGNATURE", tc.hypr)
			t.Setenv("DISPLAY", tc.display)
			t.Setenv("XDG_SESSION_TYPE", tc.xdgTyp)
			if got := isX11Session(); got != tc.x11 {
				t.Errorf("isX11Session = %v, want %v", got, tc.x11)
			}
			if got := isHyprlandSession(); got != tc.hyprland {
				t.Errorf("isHyprlandSession = %v, want %v", got, tc.hyprland)
			}
			if got := isStandaloneSession(); got != tc.standalone {
				t.Errorf("isStandaloneSession = %v, want %v", got, tc.standalone)
			}
		})
	}
}

func TestRemoveOldPreviews(t *testing.T) {
	cache := t.TempDir()
	t.Setenv("XDG_CACHE_HOME", cache)
	removeOldPreviews() // nothing there yet

	old := filepath.Join(cache, "berserker", "x11-window-previews")
	keep := filepath.Join(cache, "berserker", "colors.json")
	if err := os.MkdirAll(old, 0o755); err != nil {
		t.Fatal(err)
	}
	for _, f := range []string{filepath.Join(old, "shot-1.jpg"), keep} {
		if err := os.WriteFile(f, nil, 0o644); err != nil {
			t.Fatal(err)
		}
	}
	removeOldPreviews()
	if _, err := os.Stat(old); !os.IsNotExist(err) {
		t.Errorf("old previews are still there: %v", err)
	}
	if _, err := os.Stat(keep); err != nil {
		t.Errorf("another cache file is gone: %v", err)
	}
}
