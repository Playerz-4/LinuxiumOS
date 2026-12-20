#!/usr/bin/env python3
"""linuxium-settings — the Linuxium settings app.

A tiny GTK window holding the options that GNOME Settings doesn't ship,
starting with Lynx's wallpaper rotator (a systemd user timer).
"""

import os
import re
import subprocess

import gi

gi.require_version("Gtk", "3.0")
from gi.repository import Gtk  # noqa: E402

TIMER = "linuxium-wallpaper-rotator.timer"
OVERRIDE_DIR = os.path.expanduser(
    "~/.config/systemd/user/linuxium-wallpaper-rotator.timer.d"
)
OVERRIDE_FILE = os.path.join(OVERRIDE_DIR, "override.conf")
DEFAULT_INTERVAL = 30
INTERVALS = (15, 30, 60)


def run_user(*args, timeout=10):
    """Run `systemctl --user ...`, returning the CompletedProcess or None."""
    try:
        return subprocess.run(
            ["systemctl", "--user", *args],
            capture_output=True,
            text=True,
            timeout=timeout,
            check=False,
        )
    except (OSError, subprocess.TimeoutExpired):
        return None


def rotator_enabled():
    result = run_user("is-enabled", TIMER)
    return bool(
        result and result.returncode == 0 and result.stdout.strip() == "enabled"
    )


def set_rotator_enabled(enabled):
    args = ("enable", "--now", TIMER) if enabled else ("disable", "--now", TIMER)
    result = run_user(*args)
    if result is None or result.returncode != 0:
        detail = (result.stderr or "").strip() if result else ""
        raise RuntimeError(detail or "systemctl --user is unavailable")


def read_interval():
    try:
        with open(OVERRIDE_FILE, encoding="utf-8") as handle:
            match = re.search(r"OnUnitActiveSec=(\d+)min", handle.read())
            if match:
                value = int(match.group(1))
                if value in INTERVALS:
                    return value
    except OSError:
        pass
    return DEFAULT_INTERVAL


def write_interval(minutes):
    os.makedirs(OVERRIDE_DIR, exist_ok=True)
    with open(OVERRIDE_FILE, "w", encoding="utf-8") as handle:
        handle.write("[Timer]\nOnUnitActiveSec=%dmin\n" % minutes)
    run_user("daemon-reload")
    run_user("try-restart", TIMER)


class MainWindow(Gtk.Window):
    def __init__(self):
        super().__init__(title="Linuxium Settings")
        self.set_border_width(20)
        self.set_default_size(460, -1)
        self.connect("destroy", Gtk.main_quit)
        self._updating = False

        grid = Gtk.Grid(column_spacing=16, row_spacing=14)

        heading = Gtk.Label(xalign=0)
        heading.set_markup("<b>Lynx's wallpaper rotator</b>")
        grid.attach(heading, 0, 0, 2, 1)

        subtitle = Gtk.Label(
            label="Cycles through the six Linuxium scenes while you work. "
            "Off by default — flip the switch to opt in.",
            xalign=0,
        )
        subtitle.set_line_wrap(True)
        grid.attach(subtitle, 0, 1, 2, 1)

        rotate_label = Gtk.Label(label="Rotate wallpaper", xalign=0)
        grid.attach(rotate_label, 0, 2, 1, 1)

        self.rotate_switch = Gtk.Switch()
        self.rotate_switch.set_valign(Gtk.Align.CENTER)
        self.rotate_switch.set_active(rotator_enabled())
        self.rotate_switch.connect("notify::active", self.on_toggle)
        grid.attach(self.rotate_switch, 1, 2, 1, 1)

        interval_label = Gtk.Label(label="Switch every", xalign=0)
        grid.attach(interval_label, 0, 3, 1, 1)

        self.interval_combo = Gtk.ComboBoxText()
        for minutes in INTERVALS:
            self.interval_combo.append(str(minutes), "%d minutes" % minutes)
        self.interval_combo.set_active_id(str(read_interval()))
        self.interval_combo.connect("changed", self.on_interval)
        grid.attach(self.interval_combo, 1, 3, 1, 1)

        wallpaper_button = Gtk.Button(label="Choose wallpaper…")
        wallpaper_button.connect("clicked", self.on_choose_wallpaper)
        grid.attach(wallpaper_button, 0, 4, 1, 1)

        footer = Gtk.Label(xalign=0)
        footer.set_markup(
            "<small>Linuxium · Debian-based · GNOME — "
            "settings that GNOME doesn't ship.</small>"
        )
        grid.attach(footer, 0, 5, 2, 1)

        self.add(grid)

    def on_toggle(self, switch, _param):
        if self._updating:
            return
        desired = switch.get_active()
        try:
            set_rotator_enabled(desired)
        except RuntimeError as exc:
            self._updating = True
            switch.set_active(not desired)
            self._updating = False
            self.show_error(
                "Could not update the wallpaper rotator:\n%s" % exc
            )

    def on_interval(self, combo):
        if self._updating:
            return
        active = combo.get_active_id()
        if not active:
            return
        try:
            write_interval(int(active))
        except OSError as exc:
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
