package main

import (
	"os"
	"path/filepath"
	"strings"
)

// FindShellSource returns the Berserker shell source tree.
//
// Lookup order — first hit wins:
//  1. $BERSERKER_SHELL — explicit override for development.
//  2. The directory containing the running binary, if shell.qml is a
//     sibling/ancestor (handles `go build` outputs in ./ and ./backend).
//  3. shellPathFile (~/.local/share/berserker/shell_repo), written by the
//     installer with the install target.
//  4. The current working directory, if shell.qml is here.
//  5. $HOME/.local/src/berserker — the upstream dev default.
//  6. SystemShellDir (/usr/share/berserker) — where the Arch package
//     installs the shell.
//
// Returns "" only when nothing matched (callers must handle the empty
// case for asset lookups).
func FindShellSource() string {
	if v := os.Getenv("BERSERKER_SHELL"); v != "" {
		if _, err := os.Stat(filepath.Join(v, "shell.qml")); err == nil {
			return v
		}
	}
	if exe, err := os.Executable(); err == nil {
		parent := filepath.Dir(exe)
		if fileExists(filepath.Join(parent, "shell.qml")) {
			return parent
		}
		if filepath.Base(parent) == "backend" {
			if fileExists(filepath.Join(filepath.Dir(parent), "shell.qml")) {
				return filepath.Dir(parent)
			}
		}
		if filepath.Base(parent) == "bin" && filepath.Base(filepath.Dir(parent)) == "backend" {
			if fileExists(filepath.Join(filepath.Dir(filepath.Dir(parent)), "shell.qml")) {
				return filepath.Dir(filepath.Dir(parent))
			}
		}
	}
	if f := shellPathFile(); f != "" {
		if data, err := os.ReadFile(f); err == nil {
			dir := strings.TrimSpace(string(data))
			if fileExists(filepath.Join(dir, "shell.qml")) {
				return dir
			}
		}
	}
	if cwd, err := os.Getwd(); err == nil && fileExists(filepath.Join(cwd, "shell.qml")) {
		return cwd
	}
	if home := os.Getenv("HOME"); home != "" {
		candidate := filepath.Join(home, ".local/src/berserker")
		if fileExists(filepath.Join(candidate, "shell.qml")) {
			return candidate
		}
	}
	if fileExists(filepath.Join(SystemShellDir, "shell.qml")) {
		return SystemShellDir
	}
	return ""
}

// SystemShellDir is where the Arch package installs the shell.
const SystemShellDir = "/usr/share/berserker"

// shellPathFile names the file an installer may write with the shell's
// location: $XDG_DATA_HOME/berserker/shell_repo.
func shellPathFile() string {
	data := os.Getenv("XDG_DATA_HOME")
	if data == "" {
		home := os.Getenv("HOME")
		if home == "" {
			return ""
		}
		data = filepath.Join(home, ".local", "share")
	}
	return filepath.Join(data, "berserker", "shell_repo")
}
