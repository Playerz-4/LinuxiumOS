#!/usr/bin/env python3
"""linuxium-settings — the Linuxium settings app.

Every Linuxium feature gets a toggle here, and every feature is DISABLED
on a fresh install — flip a switch to opt in:

  * linuxium command        (privileged: flag file via pkexec helper)
  * Lynx login banner       (privileged: MOTD file via pkexec helper)
  * Wallpaper rotator       (systemd user timer, 15/30/60 min interval)
  * Linuxium terminal       (per-user GNOME Terminal profile)
  * Blue GNOME accent       (per-user accent-color, GNOME 47+)
"""

import os
import shutil
import subprocess
import threading

import gi

gi.require_version("Gtk", "3.0")
from gi.repository import GLib, Gtk  # noqa: E402

# ── paths and constants ────────────────────────────────────────────────

TIMER = "linuxium-wallpaper-rotator.timer"
HELPER = "/usr/libexec/linuxium-feature"
MOTD_ON = "/etc/update-motd.d/50-linuxium"
MOTD_OFF = "/etc/update-motd.d/50-linuxium.disabled"
CLI_FLAG = "/etc/linuxium/cli.disabled"

INTERVAL_DIR = os.path.expanduser(
    "~/.config/systemd/user/linuxium-wallpaper-rotator.timer.d"
)
INTERVAL_FILE = os.path.join(INTERVAL_DIR, "override.conf")
DEFAULT_INTERVAL = 30
INTERVALS = (15, 30, 60)

TERMINAL_UUID = "7f3a9c2e-1b5d-4e8f-9a6c-2d4e8f1a7b3c"
TERMINAL_LIST_SCHEMA = "org.gnome.Terminal.ProfilesList"
TERMINAL_LIST_PATH = "/org/gnome/terminal/legacy/profiles:/"
TERMINAL_PROFILE_SCHEMA = "org.gnome.Terminal.Legacy.Profile"
TERMINAL_PROFILE_PATH = "/org/gnome/terminal/legacy/profiles:/:%s/" % TERMINAL_UUID
TERMINAL_LIST_KEYS = {"list": "['%s']" % TERMINAL_UUID, "default": "'%s'" % TERMINAL_UUID}
TERMINAL_PROFILE_KEYS = {
    "visible-name": "'Linuxium'",
    "use-theme-colors": "false",
    "background-color": "'#0d1f45'",
    "foreground-color": "'#e8eefc'",
    "bold-color": "'#ffffff'",
    "bold-is-bright": "true",
    "palette": (
        "['#0d1f45', '#ff7b72', '#3fb950', '#d29922', '#58a6ff', '#bc8cff', "
        "'#39c5cf', '#b1bac4', '#6e7681', '#ffa198', '#56d364', '#e3b341', "
        "'#79c0ff', '#d2a8ff', '#56d4dd', '#ffffff']"
    ),
    "scrollback-lines": "10000",
}
ACCENT_SCHEMA = "org.gnome.desktop.interface"
ACCENT_KEY = "accent-color"
ACCENT_VALUE = "blue"


class CommandError(RuntimeError):
    """Raised when a settings command fails; message is user-facing."""


# ── gsettings helpers ──────────────────────────────────────────────────


def _gs_target(schema, path):
    return schema if path is None else "%s:%s" % (schema, path)


def gs_get(schema, path, key):
    proc = subprocess.run(
        ["gsettings", "get", _gs_target(schema, path), key],
        capture_output=True, text=True, check=False,
    )
    if proc.returncode != 0:
        raise CommandError(
            (proc.stderr or proc.stdout).strip() or "gsettings get failed"
        )
    return proc.stdout.strip()


def gs_get_quiet(schema, path, key):
    try:
        return gs_get(schema, path, key)
    except CommandError:
        return None


def gs_set(schema, path, key, value):
    proc = subprocess.run(
        ["gsettings", "set", _gs_target(schema, path), key, value],
        capture_output=True, text=True, check=False,
    )
    if proc.returncode != 0:
        raise CommandError(
            (proc.stderr or proc.stdout).strip() or "gsettings set failed"
        )


def gs_reset(schema, path, key):
    subprocess.run(
        ["gsettings", "reset", _gs_target(schema, path), key],
        capture_output=True, text=True, check=False,
    )


def unquote(value):
    return (value or "").strip().strip("'")


def run_user(*args, timeout=15):
    try:
        return subprocess.run(
            ["systemctl", "--user", *args],
            capture_output=True, text=True, timeout=timeout, check=False,
        )
    except (OSError, subprocess.TimeoutExpired):
        return None


# ── feature state ──────────────────────────────────────────────────────


def rotator_enabled():
    result = run_user("is-enabled", TIMER)
    return bool(result and result.returncode == 0 and result.stdout.strip() == "enabled")


def set_rotator(enabled):
    args = ("enable", "--now", TIMER) if enabled else ("disable", "--now", TIMER)
    result = run_user(*args)
    if result is None or result.returncode != 0:
        detail = (result.stderr or "").strip() if result else ""
        raise CommandError(detail or "systemctl --user is unavailable")


def read_interval():
    try:
        with open(INTERVAL_FILE, encoding="utf-8") as handle:
            import re
            match = re.search(r"OnUnitActiveSec=(\d+)min", handle.read())
            if match and int(match.group(1)) in INTERVALS:
                return int(match.group(1))
    except OSError:
        pass
    return DEFAULT_INTERVAL


def write_interval(minutes):
    try:
        os.makedirs(INTERVAL_DIR, exist_ok=True)
        with open(INTERVAL_FILE, "w", encoding="utf-8") as handle:
            handle.write("[Timer]\nOnUnitActiveSec=%dmin\n" % minutes)
    except OSError as exc:
        raise CommandError(str(exc))
    run_user("daemon-reload")
    run_user("try-restart", TIMER)


def banner_enabled():
    return os.path.isfile(MOTD_ON)


def cli_enabled():
    return not os.path.exists(CLI_FLAG)


def terminal_enabled():
    current = gs_get_quiet(TERMINAL_LIST_SCHEMA, TERMINAL_LIST_PATH, "default")
    return unquote(current) == TERMINAL_UUID


def set_terminal(enabled):
    if enabled:
        for key, value in TERMINAL_LIST_KEYS.items():
            gs_set(TERMINAL_LIST_SCHEMA, TERMINAL_LIST_PATH, key, value)
        for key, value in TERMINAL_PROFILE_KEYS.items():
            gs_set(TERMINAL_PROFILE_SCHEMA, TERMINAL_PROFILE_PATH, key, value)
    else:
        for key in TERMINAL_LIST_KEYS:
            gs_reset(TERMINAL_LIST_SCHEMA, TERMINAL_LIST_PATH, key)
        for key in TERMINAL_PROFILE_KEYS:
            gs_reset(TERMINAL_PROFILE_SCHEMA, TERMINAL_PROFILE_PATH, key)


def accent_enabled():
    current = gs_get_quiet(ACCENT_SCHEMA, None, ACCENT_KEY)
    return unquote(current) == ACCENT_VALUE


def set_accent(enabled):
    if enabled:
        gs_set(ACCENT_SCHEMA, None, ACCENT_KEY, ACCENT_VALUE)
    else:
        gs_reset(ACCENT_SCHEMA, None, ACCENT_KEY)


def privileged_args(feature_id, enabled):
    return ["pkexec", HELPER, feature_id, "on" if enabled else "off"]


# ── UI ─────────────────────────────────────────────────────────────────


class Feature:
    """One toggleable Linuxium feature."""

    def __init__(self, feature_id, title, subtitle, getter, setter,
                 privileged=False):
        self.id = feature_id
        self.title = title
        self.subtitle = subtitle
        self.getter = getter
        self.setter = setter
        self.privileged = privileged
        self.switch = None
        self.busy = False


class MainWindow(Gtk.Window):
    def __init__(self):
        super().__init__(title="Linuxium Settings")
        self.set_border_width(20)
        self.set_default_size(520, -1)
        self.connect("destroy", Gtk.main_quit)
        self._loading = False

        outer = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=14)

        heading = Gtk.Label(xalign=0)
        heading.set_markup("<b>Linuxium features</b>")
        outer.pack_start(heading, False, False, 0)

        subtitle = Gtk.Label(
            label="Every feature is disabled by default — flip a switch to "
            "opt in. Features marked (admin) will ask for your password.",
            xalign=0,
        )
        subtitle.set_line_wrap(True)
        outer.pack_start(subtitle, False, False, 0)

        self.listbox = Gtk.ListBox()
        self.listbox.set_selection_mode(Gtk.SelectionMode.NONE)
        outer.pack_start(self.listbox, False, False, 0)

        self.features = [
            Feature(
                "cli", "linuxium command",
                "Lynx in your terminal: fetch, wallpaper, doctor (admin)",
                cli_enabled, None, privileged=True,
            ),
            Feature(
                "motd", "Lynx login banner",
                "ASCII Lynx greets you at every terminal login (admin)",
                banner_enabled, None, privileged=True,
            ),
            Feature(
                "rotator", "Wallpaper rotator",
                "Switches to the next Lynx scene automatically",
                rotator_enabled, set_rotator,
            ),
            Feature(
                "terminal", "Linuxium terminal",
                "Navy profile with blue accents in GNOME Terminal",
                terminal_enabled, set_terminal,
            ),
            Feature(
                "accent", "Blue GNOME accent",
                "Matching accent colour for GNOME 47+ apps",
                accent_enabled, set_accent,
            ),
        ]

        self.interval_combo = Gtk.ComboBoxText()
        for minutes in INTERVALS:
            self.interval_combo.append(str(minutes), "%d minutes" % minutes)
        self.interval_combo.set_active_id(str(read_interval()))
        self.interval_combo.connect("changed", self.on_interval)

        for feature in self.features:
            self.listbox.add(self.build_row(feature))

        buttons = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10)
        wallpaper_button = Gtk.Button(label="Choose wallpaper…")
        wallpaper_button.connect("clicked", self.on_choose_wallpaper)
        buttons.pack_start(wallpaper_button, False, False, 0)
        outer.pack_start(buttons, False, False, 0)

        footer = Gtk.Label(xalign=0)
        footer.set_markup(
            "<small>Linuxium · Debian-based · GNOME — "
            "settings that GNOME doesn't ship.</small>"
        )
        outer.pack_start(footer, False, False, 0)

        self.add(outer)
        self.load_states()

    def build_row(self, feature):
        row = Gtk.ListBoxRow()
        box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
        box.set_border_width(8)

        text = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=2)
        title = Gtk.Label(label=feature.title, xalign=0)
        title.set_markup("<b>%s</b>" % feature.title)
        sub = Gtk.Label(label=feature.subtitle, xalign=0)
        sub.set_opacity(0.75)
        sub.set_line_wrap(True)
        text.pack_start(title, False, False, 0)
        text.pack_start(sub, False, False, 0)
        box.pack_start(text, True, True, 0)

        if feature.id == "rotator":
            self.interval_combo.set_valign(Gtk.Align.CENTER)
            box.pack_start(self.interval_combo, False, False, 0)

        switch = Gtk.Switch()
        switch.set_valign(Gtk.Align.CENTER)
        switch.connect("notify::active", self.on_toggle, feature)
        feature.switch = switch
        box.pack_start(switch, False, False, 0)

        row.add(box)
        return row

    def load_states(self):
        self._loading = True
        for feature in self.features:
            try:
                feature.switch.set_active(bool(feature.getter()))
            except Exception:
                feature.switch.set_active(False)
        self.interval_combo.set_sensitive(rotator_enabled())
        self._loading = False

    def on_toggle(self, switch, _param, feature):
        if self._loading or feature.busy:
            return
        desired = switch.get_active()

        if feature.id == "rotator":
            self.interval_combo.set_sensitive(desired)

        if feature.privileged:
            self.run_privileged(feature, desired)
            return

        try:
            feature.setter(desired)
        except CommandError as exc:
            self.revert(switch, desired)
            self.show_error("Could not update “%s”:\n%s" % (feature.title, exc))

    def run_privileged(self, feature, desired):
        if not shutil.which("pkexec"):
            self.revert(feature.switch, desired)
            self.show_error(
                "pkexec (PolicyKit) is required to change “%s”."
                % feature.title
            )
            return
        if not os.path.isfile(HELPER):
            self.revert(feature.switch, desired)
            self.show_error("Missing helper: %s" % HELPER)
            return

        feature.busy = True
        feature.switch.set_sensitive(False)
        command = privileged_args(feature.id, desired)

        def worker():
            try:
                proc = subprocess.run(
                    command, capture_output=True, text=True, timeout=180,
                    check=False,
                )
                returncode = proc.returncode
                stderr = (proc.stderr or "").strip()
            except Exception as exc:  # noqa: BLE001
                returncode, stderr = -1, str(exc)
            GLib.idle_add(
                self.finish_privileged, feature, desired, returncode, stderr
            )

        threading.Thread(target=worker, daemon=True).start()

    def finish_privileged(self, feature, desired, returncode, stderr):
        feature.busy = False
        feature.switch.set_sensitive(True)
        if returncode == 0:
            return False
        if returncode == 126:
            # Authentication dismissed — quietly revert.
            self.revert(feature.switch, desired)
            return False
        self.revert(feature.switch, desired)
        detail = stderr or ("pkexec exited with %d" % returncode)
        self.show_error(
            "Could not update “%s”:\n%s" % (feature.title, detail)
        )
        return False

    def revert(self, switch, desired):
        self._loading = True
        switch.set_active(not desired)
        self._loading = False

    def on_interval(self, combo):
        if self._loading:
            return
        active = combo.get_active_id()
        if not active:
            return
        try:
            write_interval(int(active))
        except CommandError as exc:
            self.show_error("Could not save the interval:\n%s" % exc)

    def on_choose_wallpaper(self, _button):
        try:
            subprocess.Popen(
                ["gnome-control-center", "background"],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
            )
        except OSError:
            self.show_error(
                "gnome-control-center was not found.\n"
                "Pick a scene instead: linuxium wallpaper list"
            )

    def show_error(self, message):
        dialog = Gtk.MessageDialog(
            transient_for=self,
            flags=0,
            message_type=Gtk.MessageType.ERROR,
            buttons=Gtk.ButtonsType.CLOSE,
            text="Linuxium Settings",
        )
        dialog.format_secondary_text(message)
        dialog.run()
        dialog.destroy()


def main():
    window = MainWindow()
    window.show_all()
    Gtk.main()


if __name__ == "__main__":
    main()
