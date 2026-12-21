package main

import (
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
)

// On XFCE there is no config file to include: the shell writes its binds
// into xfconf itself (ShellKeybinds.qml), and the XFCE edition
// (berserk-config-xfce) starts Berserker from /etc/xdg/autostart. Its start
// script runs `berserker install xfce` at every login, which takes
// xfce4-panel out of the user's session: the panel's entry in the Failsafe
// session (xfce4-session's xfconf channel) runs `true` instead. That is the
// user's own xfconf value, so `berserker remove xfce` brings back the
// system default. Install is idempotent and quiet when nothing changes.
//
// Before the edition shipped the autostart entry, install wrote files to
// ~/.config/autostart (Berserker, and Hidden=true for polybar and
// xfce4-notifyd); install and remove delete those (they carry a marker):
// a ~/.config/autostart/berserker.desktop would shadow the edition's.

const (
	xfceMarker        = "X-Berserker-Install=true"
	xfceNoPanelMarker = "berserker-no-panel"
	xfceSessionCh     = "xfce4-session"
)

// xfconfQuery runs xfconf-query; replaced in tests.
var xfconfQuery = func(args ...string) (string, error) {
	out, err := exec.Command("xfconf-query", args...).CombinedOutput()
	return string(out), err
}

// Autostart files older installs wrote (with xfceMarker)
var xfceOldAutostartFiles = []string{"berserker.desktop", "polybar.desktop", "xfce4-notifyd.desktop"}

func autostartDir() string {
	return filepath.Join(configHome(), "autostart")
}

func isOurAutostart(content string) bool {
	for _, line := range strings.Split(content, "\n") {
		if strings.TrimSpace(line) == xfceMarker {
			return true
		}
	}
	return false
}

// failsafeClients maps the Failsafe session's ClientN_Command keys to their
// values, from `xfconf-query -c xfce4-session -l -v`.
func failsafeClients(listing string) map[string]string {
	clients := map[string]string{}
	for _, line := range strings.Split(listing, "\n") {
		fields := strings.Fields(line)
		if len(fields) < 2 {
			continue
		}
		key := fields[0]
		if strings.HasPrefix(key, "/sessions/Failsafe/Client") && strings.HasSuffix(key, "_Command") {
			clients[key] = strings.Join(fields[1:], " ")
		}
	}
	return clients
}

func isPanelCommand(value string) bool {
	v := strings.Trim(value, "[]")
	return v == "xfce4-panel" || strings.HasSuffix(v, "/xfce4-panel")
}

func isNoPanelCommand(value string) bool {
	return strings.Contains(value, xfceNoPanelMarker)
}

// savedSessionsWithPanel lists the user's saved XFCE sessions that start
// xfce4-panel: they win over the Failsafe session at login.
func savedSessionsWithPanel() []string {
	cache := os.Getenv("XDG_CACHE_HOME")
	if cache == "" {
		cache = filepath.Join(os.Getenv("HOME"), ".cache")
	}
	files, _ := filepath.Glob(filepath.Join(cache, "sessions", "xfce4-session-*"))
	var withPanel []string
	for _, f := range files {
		if data, err := os.ReadFile(f); err == nil && strings.Contains(string(data), "xfce4-panel") {
			withPanel = append(withPanel, f)
		}
	}
	return withPanel
}

// removeOldAutostart deletes the autostart files an older install wrote.
func removeOldAutostart() int {
	status := 0
	for _, name := range xfceOldAutostartFiles {
		path := filepath.Join(autostartDir(), name)
		data, err := os.ReadFile(path)
		if err != nil || !isOurAutostart(string(data)) {
			continue
		}
		if err := os.Remove(path); err != nil {
			fmt.Fprintln(os.Stderr, "Error:", err)
			status = 1
			continue
		}
		fmt.Printf("Removed %s\n", path)
	}
	return status
}

func runXfceInstall() int {
	status := removeOldAutostart()

	listing, err := xfconfQuery("-c", xfceSessionCh, "-l", "-v")
	if err != nil {
		fmt.Fprintln(os.Stderr, "Error: can't read xfce4-session's settings:", strings.TrimSpace(listing))
		return 1
	}
	for key, value := range failsafeClients(listing) {
		if !isPanelCommand(value) {
			continue
		}
		if out, err := xfconfQuery("-c", xfceSessionCh, "-p", key, "-n", "-a", "-t", "string", "-s", "true", "-t", "string", "-s", xfceNoPanelMarker); err != nil {
			fmt.Fprintln(os.Stderr, "Error: can't change", key+":", strings.TrimSpace(out))
			status = 1
			continue
		}
		fmt.Printf("xfce4-panel no longer starts with the session (%s).\n", key)
	}
	for _, f := range savedSessionsWithPanel() {
		fmt.Printf("Note: the saved session %s still starts xfce4-panel; clear saved sessions in Session and Startup, or quit the panel (xfce4-panel --quit) and save the session.\n", f)
	}
	return status
}

func runXfceRemove() int {
	status := removeOldAutostart()
	listing, err := xfconfQuery("-c", xfceSessionCh, "-l", "-v")
	if err != nil {
		fmt.Fprintln(os.Stderr, "Error: can't read xfce4-session's settings:", strings.TrimSpace(listing))
		return 1
	}
	for key, value := range failsafeClients(listing) {
		if !isNoPanelCommand(value) {
			continue
		}
		if out, err := xfconfQuery("-c", xfceSessionCh, "-p", key, "-r"); err != nil {
			fmt.Fprintln(os.Stderr, "Error: can't reset", key+":", strings.TrimSpace(out))
			status = 1
			continue
		}
		fmt.Printf("xfce4-panel starts with the session again (%s).\n", key)
	}
	return status
}
