package main

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
)

// fakeXfconf is an in-memory xfce4-session channel: user values over
// system defaults, as xfconfd keeps them.
type fakeXfconf struct {
	defaults map[string]string
	user     map[string]string
}

func (f *fakeXfconf) value(key string) string {
	if v, ok := f.user[key]; ok {
		return v
	}
	return f.defaults[key]
}

func (f *fakeXfconf) run(args ...string) (string, error) {
	joined := strings.Join(args, " ")
	switch {
	case strings.Contains(joined, "-l -v"):
		var b strings.Builder
		keys := map[string]bool{}
		for k := range f.defaults {
			keys[k] = true
		}
		for k := range f.user {
			keys[k] = true
		}
		for k := range keys {
			b.WriteString(k + "    " + f.value(k) + "\n")
		}
		return b.String(), nil
	case strings.HasSuffix(joined, " -r"):
		delete(f.user, args[3])
		return "", nil
	default:
		// -c ch -p key -n -a -t string -s v1 -t string -s v2
		var vals []string
		for i := 0; i < len(args)-1; i++ {
			if args[i] == "-s" {
				vals = append(vals, args[i+1])
			}
		}
		f.user[args[3]] = "[" + strings.Join(vals, ",") + "]"
		return "", nil
	}
}

func TestXfceInstallRemove(t *testing.T) {
	dir := t.TempDir()
	t.Setenv("XDG_CONFIG_HOME", dir)
	t.Setenv("XDG_CACHE_HOME", filepath.Join(dir, "cache"))
	fake := &fakeXfconf{
		defaults: map[string]string{
			"/sessions/Failsafe/Client0_Command": "[xfwm4]",
			"/sessions/Failsafe/Client2_Command": "[xfce4-panel]",
			"/sessions/Failsafe/Count":           "5",
		},
		user: map[string]string{},
	}
	saved := xfconfQuery
	xfconfQuery = fake.run
	defer func() { xfconfQuery = saved }()

	// An older install's files (with the marker) go; the user's own stay
	auto := filepath.Join(dir, "autostart")
	if err := os.MkdirAll(auto, 0o755); err != nil {
		t.Fatal(err)
	}
	own := "[Desktop Entry]\nName=Polybar\nExec=my-bar\n"
	old := "[Desktop Entry]\nName=Berserker\nExec=berserker\n" + xfceMarker + "\n"
	for name, content := range map[string]string{"polybar.desktop": own, "berserker.desktop": old, "xfce4-notifyd.desktop": "[Desktop Entry]\nHidden=true\n" + xfceMarker + "\n"} {
		if err := os.WriteFile(filepath.Join(auto, name), []byte(content), 0o644); err != nil {
			t.Fatal(err)
		}
	}

	if code := runXfceInstall(); code != 0 {
		t.Fatalf("install = %d", code)
	}
	for _, f := range []string{"berserker.desktop", "xfce4-notifyd.desktop"} {
		if fileExists(filepath.Join(auto, f)) {
			t.Fatalf("old %s still there", f)
		}
	}
	if data, _ := os.ReadFile(filepath.Join(auto, "polybar.desktop")); string(data) != own {
		t.Fatalf("user's polybar.desktop changed: %q", data)
	}
	if v := fake.value("/sessions/Failsafe/Client2_Command"); v != "[true,"+xfceNoPanelMarker+"]" {
		t.Fatalf("panel client = %q", v)
	}
	if v := fake.value("/sessions/Failsafe/Client0_Command"); v != "[xfwm4]" {
		t.Fatalf("xfwm4 client = %q", v)
	}
	// Every login runs install again: nothing changes
	if code := runXfceInstall(); code != 0 {
		t.Fatalf("second install = %d", code)
	}
	if v := fake.value("/sessions/Failsafe/Client2_Command"); v != "[true,"+xfceNoPanelMarker+"]" {
		t.Fatalf("panel client after second install = %q", v)
	}

	if code := runXfceRemove(); code != 0 {
		t.Fatalf("remove = %d", code)
	}
	if data, _ := os.ReadFile(filepath.Join(auto, "polybar.desktop")); string(data) != own {
		t.Fatalf("remove touched the user's polybar.desktop: %q", data)
	}
	if v := fake.value("/sessions/Failsafe/Client2_Command"); v != "[xfce4-panel]" {
		t.Fatalf("panel client after remove = %q", v)
	}
}

func TestFailsafeClients(t *testing.T) {
	listing := "/sessions/Failsafe/Client2_Command           [xfce4-panel]\n" +
		"/sessions/Failsafe/Client2_Priority          25\n" +
		"/sessions/FailsafeWayland/Client1_Command    [xfce4-panel]\n" +
		"/general/LockCommand                         \n"
	got := failsafeClients(listing)
	if len(got) != 1 || got["/sessions/Failsafe/Client2_Command"] != "[xfce4-panel]" {
		t.Fatalf("failsafeClients = %v", got)
	}
	if !isPanelCommand("[xfce4-panel]") || isPanelCommand("[xfwm4]") || !isNoPanelCommand("[true,berserker-no-panel]") {
		t.Fatal("panel command checks")
	}
}
