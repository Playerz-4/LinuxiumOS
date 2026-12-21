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
- **Branded neofetch** — `neofetch` comes preinstalled and draws Lynx
  as its ASCII logo, rendered from the mascot artwork.
- **Calamares installer** — *Install Linuxium* in the app grid opens
  the smooth graphical installer with admin rights (Debian's wrapper
  handles the escalation; the boot menus carry no installer entry and
  debian-installer is gone).
- **Everything as code** — build manifest in YAML, all actions as shell
  scripts, CI as GitHub Actions.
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
├── dconf/00-linuxium       GNOME system defaults (wallpaper, favourites)
├── neofetch/               neofetch wrapper, system config, Lynx ASCII logo
├── calamares/              installer settings, branding, module overlays
├── installer/              Calamares app launcher + live polkit rule
├── gnome-background-properties/linuxium.xml
└── grub/grub-defaults.cfg  GRUB drop-in (theme, gfxmode, quiet splash)

assets/
├── mascot/                 the Linuxium penguin (boot logo source)
└── wallpapers/             six scenes shipped in the OS

plymouth/linuxium/          the boot splash theme (Ubuntu-style, GPL-2.0)
grub/theme/                 GRUB menu theme (background + selection + icons)
third_party/neofetch/       vendored neofetch 7.1.0 (MIT, archived upstream)

live-build/                 live-build tree for the ISO
├── auto/config             lb config, driven by config/linuxium.yml
├── auto/build              lb build
└── config/                 package list, chroot hooks, boot menus, includes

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
- `neofetch` © 2015-2020 Dylan Araps, [MIT](third_party/neofetch/LICENSE.md),
  vendored unmodified at 7.1.0 — Debian trixie no longer packages it.
- LinuxiumOS itself is distributed under the [GPL-2.0](LICENSE).
- Mascot and wallpapers: Linuxium artwork.
