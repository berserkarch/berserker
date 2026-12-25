# XFCE edition: changes `berserk-config-xfce` needs for Berserker

Record of what the XFCE edition changed for Berserker. Tested in the
maintainer's VM and published as `berserk-config-xfce` 0.6.0-1 with
`berserker` 0.2.3-1 (2026-12-21).

## What the edition ships today (0.5.8-1, checked 2026-12-21)

Extracted from the pacman cache into `~/Projects/berserk-config-xfce-0.5.8-1/`.
`.PKGINFO` url: https://github.com/thehackersbrain/berserk-config-xfce.

- Depends only on `berserk-polybar` (which owns `/etc/xdg/autostart/polybar.desktop`
  and `/usr/local/bin/polybar-launch`, the bar actually in use).
- xfconf skel, in both `/etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/`
  and `/usr/share/berserkarch/home/skel/...` (identical copies): `thunar`,
  `xfce4-desktop`, `xfce4-keyboard-shortcuts`, `xfce4-panel`,
  `xfce4-power-manager`, `xfce4-terminal`, `xfwm4`, `xsettings` (+ a `.bak`).
- `/etc/lightdm/lightdm-gtk-greeter.conf.new` (copied over the real one by
  `post_install`/`post_upgrade`) and `/etc/xdg/picom.conf.new`, both from
  Kali's themes, though the system uses SDDM and has no picom.
- `xfce4-panel.xml`: one empty panel (no plugins), 16px, bottom, opacity 0;
  a placeholder so xfce4-panel, which xfce4-session starts, shows nothing.
- `xfce4-desktop.xml`: `berserkarch.png`, `image-style` 5 (zoom), only for
  monitors `eDP-1`/`eDP1`/`LVDS1`/`VGA1`; xfdesktop adds other monitors
  (e.g. `Virtual-1` in a VM) itself.
- `xfwm4.xml`: 5 workspaces, compositing on, theme `Kali-Dark`.
- `xsettings.xml`: GTK `Kali-Dark`, icons `Flat-Remix-Blue-Dark`, cursor
  `Sunity-cursors`, Cantarell / FiraCode Nerd Font.
- `post_install` text still says "overwrite your existing Openbox
  configuration" and tells users to copy kitty and polybar configs.

## Changes made in 0.6.0-1 (2026-12-21, source: `berserk-config-xfce/` in the `berserk-core-src` repo)

Tested in the VM and published. Needs `berserker` 0.2.3.

- [x] Depends on `berserker>=0.2.3` and the XFCE pieces Berserker wraps
      (`xfce4-session xfwm4 xfdesktop xfce4-settings xfconf
      xfce4-power-manager xfce4-screensaver`, all in `extra`).
      `berserk-polybar` dropped: `conflicts` with it, so pacman offers to
      remove it on upgrade (not `replaces`, which would offer the edition
      to every system with polybar installed) (only this edition used it; seen live,
      polybar ran under Berserker's bar and reserved 34px).
- [x] Berserker starts with every XFCE login, existing users included:
      `/etc/xdg/autostart/berserker.desktop` (`OnlyShowIn=XFCE;`) runs
      `/usr/share/berserkarch/scripts/berserker-xfce-start`, which runs
      `berserker install xfce` (takes xfce4-panel out of the user's
      Failsafe session with a user-level xfconf value; idempotent), quits
      this login's xfce4-panel and execs `berserker`. No manual step.
- [x] New accounts: the Failsafe session without xfce4-panel comes from
      the vendor `xfce4-session.xml` (below); the empty placeholder
      `xfce4-panel.xml` is gone.
- [x] OTA layout: the xfconf defaults
      live in `/etc/xdg/xdg-berserkarch/xfce4/xfconf/` instead of skel, and
      `/etc/profile.d/berserkarch-xfce.sh` puts that directory first in
      `XDG_CONFIG_DIRS` in XFCE sessions (Xubuntu's layout). xfconf merges
      every config directory per property, first wins, user values win
      over all. At the first login after the upgrade,
      `berserker-xfce-start` resets every setting still equal to 0.5.8's
      default (list in `/usr/share/berserkarch/xfce/`), once, so those
      users follow the package too and Super+D/T/Tab go to Berserker.
- [x] SDDM preselected "Xfce Session (Wayland)" on a fresh install (no
      remembered session, Wayland sessions listed first): black screen.
      The edition's `post_install` now writes the X11 session into
      `/var/lib/sddm/state.conf` while none is remembered.
- [x] Notifications: nothing in the edition. Berserker takes
      `org.freedesktop.Notifications` over at start (stopping xfce4-notifyd
      or dunst); the package can't hide xfce4-notifyd's own autostart file.
- [x] Skel shortcuts freed for Berserker: `Super+D` (was xfwm4 show
      desktop; Berserker's dashboard), `Super+T` (was kitty, also on
      `Super+Return`; Berserker's tmux), `Super+Tab` (was xfwm4 switch
      window, also on `Alt+Tab`; Berserker's overview until 0.5.0, now
      free). Existing users keep
      theirs: Berserker skips those keys there and says so in Settings > Binds.
- [x] Launcher key (tap of Super): a bare `Super_L` shortcut stops xfwm4's
      `Super+<key>` shortcuts (seen live), so Berserker runs `xcape`
      (`berserker` dependency) to turn a lone tap into `XF86Launch5`. Don't
      bind `Super_L` in the skel.
- [x] Brightness keys stay with xfce4-power-manager
      (`handle-brightness-keys`); Berserker skips them while that is set.
- [x] `post_install` text: no Openbox or polybar; says Berserker autostarts
      and how to undo it.
- [x] LightDM and picom removed: the edition logs in through SDDM
      (`berserk-sddm-theme`) and xfwm4 composites itself, so Kali's
      `lightdm-gtk-greeter.conf` and `picom.conf` (downloaded at build
      time) are gone, and so is `change_theme`. Upgrading from before 0.6.0
      deletes the unowned `/etc/lightdm/lightdm-gtk-greeter.conf` the old
      install wrote, unless `lightdm-gtk-greeter` is installed. The build
      downloads nothing now.

Not changed: the skel XML files start with a copyright comment before
`<?xml ...?>` (xmllint rejects that, xfconf reads it); left as it was.

## Kept on XFCE (Berserker wraps them, no change needed)

- xfwm4: workspaces and windows through EWMH (`X11Wm`); workspace keys stay
  in xfwm4's shortcuts.
- xfdesktop: Berserker sets the wallpaper through `xfconf-query -c
  xfce4-desktop` (every workspace of every active monitor).
- xfsettingsd: applies Berserker's shortcuts (`/commands/custom/*` entries
  ending in `berserker-bind`) and keeps choosing the GTK/icon theme.
- xfce4-power-manager and xfce4-screensaver: idle, DPMS, suspend and lock
  (Berserker locks through `xflock4`; caffeine is xfpm's presentation mode).
- xfce4-session: logout (`xfce4-session-logout --logout`).
