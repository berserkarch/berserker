.pragma library

// Decides what PresetsService has to do to keep presets and the live config
// (~/.config/berserker/config) in step. Pure functions: no files, no QML.
//
// The "base" is the config as it was when the active preset was last applied
// or saved. Live differs from the base: the user changed something. The
// shipped preset differs from the base: a package update changed it.

// Config files a preset holds
var MODULES = ["theme", "bar", "workspaces", "overview", "notch", "compositor", "performance", "desktop", "lockscreen", "dock"];

var DEFAULT_PRESET = "Berserker Default";

// About the machine, not the look: kept when a preset is applied, and
// changing them doesn't count as changing the preset.
var MACHINE_KEYS = { theme: ["x11WallpaperDirs", "x11WallpaperMode"] };

// Also flipped from a shortcut (pinning the bar). On a shipped preset that
// alone creates no preset, and an update to the preset leaves it alone.
var SESSION_KEYS = { bar: ["pinnedOnStartup"] };

function canonical(value) {
    if (Array.isArray(value))
        return "[" + value.map(canonical).join(",") + "]";
    if (value && typeof value === "object")
        return "{" + Object.keys(value).sort().map(k => JSON.stringify(k) + ":" + canonical(value[k])).join(",") + "}";
    return JSON.stringify(value === undefined ? null : value);
}

function without(data, keys) {
    var out = Object.assign({}, data);
    keys.forEach(k => delete out[k]);
    return out;
}

// Modules whose settings differ. Both sides must be normalized.
function changedModules(a, b, ignoreSession) {
    return MODULES.filter(m => {
        var skip = (MACHINE_KEYS[m] || []).concat(ignoreSession ? SESSION_KEYS[m] || [] : []);
        return canonical(without(a[m], skip)) !== canonical(without(b[m], skip));
    });
}

// Every module, complete: missing settings get their default.
// normalize(module, data) comes from Config.
function normalizeAll(files, normalize) {
    var out = {};
    MODULES.forEach(m => out[m] = normalize(m, files[m]));
    return out;
}

// The config after applying a preset over the live one. Modules the preset
// doesn't have stay as they are. live must be normalized.
function applied(preset, live, normalize, keepSession) {
    var out = {};
    MODULES.forEach(m => {
        if (preset[m] === undefined) {
            out[m] = live[m];
            return;
        }
        out[m] = Object.assign({}, normalize(m, preset[m]));
        (MACHINE_KEYS[m] || []).concat(keepSession ? SESSION_KEYS[m] || [] : []).forEach(k => out[m][k] = live[m][k]);
    });
    return out;
}

// input: {
//   active: name of the active preset,
//   preset: null if it doesn't exist, else { official, files },
//   base:   null, or { name, files },
//   live:   files,
//   starting: true for the first check after the shell starts
// }
// Returns { action, live, modules, files }:
//   none
//   record  only remember live as the base
//   fork    save live as a new user preset and make it active
//   save    write `modules` of live into the active user preset
//   update  write `modules` of `files` to the live config
function decide(input, normalize) {
    var live = normalizeAll(input.live, normalize);
    var base = input.base && input.base.name === input.active ? normalizeAll(input.base.files, normalize) : null;
    var result = (action, modules, files) => ({ action: action, live: live, modules: modules || [], files: files || live });

    // Deleted, or no longer shipped: the look stays until it's changed
    if (!input.preset)
        return result(!base || changedModules(live, base, true).length > 0 ? "fork" : "none");

    var official = input.preset.official;

    if (!base) {
        // First run with this feature, or a write that was cut short
        var expected = applied(input.preset.files, live, normalize, official);
        var differs = changedModules(live, expected, official);
        if (differs.length === 0)
            return result("record");
        // Only defaults where the shipped preset should be: a new account
        // whose files weren't copied in time, not somebody's choice
        var plain = normalizeAll({}, normalize);
        var edited = changedModules(live, plain, official).filter(m => differs.indexOf(m) !== -1);
        if (official && edited.length === 0)
            return result("update", differs, expected);
        return result("fork");
    }

    var changed = changedModules(live, base, official);
    if (changed.length > 0)
        return official ? result("fork") : result("save", changed);

    if (official && input.starting) {
        var next = applied(input.preset.files, live, normalize, true);
        var updated = changedModules(next, live, true);
        if (updated.length > 0)
            return result("update", updated, next);
    }
    return result("none");
}

// "X" -> "X (Custom)", then "X (Custom 2)", ...: never a name in use.
function customName(name, taken) {
    var stem = name.replace(/ \(Custom(?: \d+)?\)$/, "");
    for (var i = 1; ; i++) {
        var suffix = i === 1 ? "Custom" : "Custom " + i;
        var candidate = stem === "" ? suffix : stem + " (" + suffix + ")";
        if (taken.indexOf(candidate) === -1)
            return candidate;
    }
}

// A preset name is a folder name.
function validName(name) {
    return name !== "" && name[0] !== "." && !/[\/\n\x1e]/.test(name);
}
