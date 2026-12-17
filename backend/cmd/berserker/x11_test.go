package main

import (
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
