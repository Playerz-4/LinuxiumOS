# LinuxiumOS

![Linuxium mascot](assets/mascot/linuxium-mascot-1024.png)

**Linuxium** is a Debian-based Linux distribution that ships the **GNOME**
desktop, wears **Lynx — the Linuxium penguin — as its boot logo**, and boots
with an **Ubuntu-style splash screen** — night-navy background, mascot
centred, five progress dots below.

![Linuxium boot screen](docs/boot-preview.png)

## Features

- **Debian base** — built from Debian *trixie* with live-build; `apt` works
  exactly as you expect.
- **GNOME desktop** — `task-gnome-desktop` + GDM, with Linuxium defaults
  (wallpaper, favourite apps) via dconf.
- **Mascot boot logo** — Lynx, the penguin, appears on the GRUB menu
  background and as the Plymouth splash logo.
- **Ubuntu-style booting screen** — the splash is adapted from Ubuntu's
  `ubuntu-logo` Plymouth theme: centred logo, five-dot progress indicator,
  boot messages, fsck status line and passphrase prompt support.
- **Wallpaper collection** — six Linuxium scenes installed to
  `/usr/share/backgrounds/linuxium` and registered with GNOME Settings.
- **Everything as code** — build manifest in YAML, all actions as shell
  scripts, CI as GitHub Actions.

## Unique features

- **`linuxium` CLI** — Lynx in your terminal, pure POSIX sh with zero
  dependencies:
  - `linuxium` / `linuxium fetch` — ASCII Lynx banner plus OS, kernel,
    GNOME, uptime, splash theme and package count
  - `linuxium wallpaper list|next|prev|random|set <name>` — cycle the six
    shipped scenes (updates background *and* lock screen)
  - `linuxium doctor` — ✓/✗ health check of every piece of branding
    (os-release, splash, GRUB, dconf, CLI, banner, rotator)
  - `linuxium splash` — current Plymouth status and rebuild command
  - `linuxium tip` — a random tip, signed by Lynx
- **Lynx greets you at login** — `/etc/update-motd.d/50-linuxium` draws the
  ASCII penguin with the OS name on every local or SSH terminal login.
- **Wallpaper rotator (opt-in)** — a systemd *user* timer
  (`linuxium-wallpaper-rotator.timer`) that switches to the next Lynx scene
  every 30 minutes (15/30/60 selectable). **Off by default**: turn it on
  from **Linuxium Settings** in the app grid, or run
  `linuxium wallpaper rotator on`.
- **Linuxium Settings** — a small GTK app (app grid → *Linuxium Settings*)
  for the options GNOME doesn't ship: the wallpaper-rotator toggle and
  interval, plus a shortcut to the Background panel.
- **Branded terminal** — GNOME Terminal defaults to the "Linuxium" profile:
  navy background, blue accents, GitHub-dark palette, 10 000 lines of
  scrollback — set through system dconf defaults.
- **Blue GNOME accent** — `accent-color='blue'` matches the mascot on
  GNOME 47+ (harmlessly ignored on older versions).
- **Live session identity** — the live environment boots with
  `hostname=linuxium username=linuxium` instead of generic Debian defaults.

## Boot screens

| GRUB (mascot menu logo)                    | Plymouth (Ubuntu-style splash)          |
| ------------------------------------------ | ---------------------------------------- |
| ![GRUB theme](grub/theme/background.png)   | ![Splash](docs/boot-preview.png)         |

## Repository layout

```
config/                     OS configuration (single source of truth)
├── linuxium.yml            build manifest: distro, ISO, branding, packages
├── os-release              /etc/os-release content
├── dconf/00-linuxium       GNOME system defaults
├── gnome-background-properties/linuxium.xml
└── grub/grub-defaults.cfg  GRUB drop-in (theme, gfxmode, quiet splash)

assets/
├── mascot/                 the Linuxium penguin (boot logo source)
└── wallpapers/             six scenes shipped in the OS

plymouth/linuxium/          the boot splash theme (Ubuntu-style, GPL-2.0)
grub/theme/                 GRUB menu theme (starry-night artwork + icons)

live-build/                 live-build tree for the ISO
├── auto/config             lb config, driven by config/linuxium.yml
├── auto/build              lb build
└── config/                 package list, chroot hooks, preseed, includes

scripts/                    every action, as .sh
.github/workflows/          every CI/CD action, as .yml
```

## Building the ISO

```bash
# one-time: install live-build and friends
./scripts/setup-build-deps.sh

# build (reads config/linuxium.yml, syncs branding, runs lb config + lb build)
./scripts/build-iso.sh
# -> build/linuxium-1.0-amd64.iso + .sha256
```

Or use the GitHub Actions workflows:

| Workflow              | Trigger              | What it does                             |
| --------------------- | -------------------- | ---------------------------------------- |
| `CI`                  | push / pull request  | shellcheck, YAML + manifest validation, renders the boot preview |
| `Build ISO`           | manual dispatch      | builds the live ISO, uploads it as an artifact |
| `Release`             | tag `v*`             | builds the ISO and publishes a GitHub release |

## Applying branding to an existing Debian + GNOME system

```bash
sudo ./scripts/install-plymouth-theme.sh   # Ubuntu-style splash with mascot
sudo ./scripts/install-grub-theme.sh       # mascot GRUB menu background
sudo ./scripts/install-branding.sh         # os-release, wallpapers, GNOME defaults
# or all three:
make install-all
```

## Development

```bash
make validate   # same checks CI runs (bash -n, shellcheck, YAML, consistency)
make preview    # re-render docs/boot-preview.png from the mascot + palette
make assets     # regenerate theme images after changing the artwork
```

The build manifest (`config/linuxium.yml`) is the single source of truth:
distribution, ISO metadata and the package list are all read from it by
`live-build/auto/config` and `scripts/sync-includes.sh`.

## Credits & license

- The Plymouth splash (`plymouth/linuxium/linuxium.script`) is adapted from
  Ubuntu's `ubuntu-logo` theme — original work © 2009 Canonical Ltd.,
  written by Alberto Milone, based on Charlie Brej's script plugin example.
- LinuxiumOS itself is distributed under the [GPL-2.0](LICENSE).
- Mascot and wallpapers: Linuxium artwork.
