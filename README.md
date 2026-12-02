# Simple Game Boot Utility (SGBU)

Scripts to create an **automatic boot menu** on TTY1, integrate gamepad support, and get Steam (GamepadUI) + RetroArch booting straight into a console-like experience — with Vulkan driver selection, Bluetooth setup, and bundled controller/emulator configs.

> ⚠️ **Warning:** This is experimental and modifies system files (pacman/apt/emerge repos, autologin, udev rules, group memberships). Review the scripts before running them, and test in a disposable environment first.

---

## Which script do I run?

| Script | Status | Notes |
|---|---|---|
| **`SGBU.sh`** | ✅ **Active — use this one** | Multi-distro installer. Supports **Arch Linux, Debian/Ubuntu, and Gentoo**. This is where new features land first. |
| `install_sgbu_arch.sh` | 🟡 **Deprecated** | Arch-only installer. Being phased out in favor of `SGBU.sh` now that the multi-distro script has full feature parity. Still functional, but won't receive new features going forward. |
| `SGBU-debian-testing.sh` / `SGBU-debian-old.sh` | 🗄️ **Deprecated / archived** | Early Debian-specific experiments, superseded by `SGBU.sh`. Kept in `old/` for reference only — do not use for new installs. |

> `SGBU.sh` remains the installer and boot-menu action script. The graphical XMB shell lives in `xmb-desktop.sh`; `xmb-ui.sh` remains the terminal fallback. Run `bash test_ui.sh` from an X11 desktop to preview the graphical shell, or from a text-only terminal for the terminal preview.

If you're starting fresh, **run `SGBU.sh`**.

---

## Features

* **Automatic Boot Menu** (`bootmenu.sh`, installed to `/usr/local/bin/`)
  `SGBU.sh` can launch the graphical XMB shell on TTY1 using Xorg and Openbox. It discovers installed applications from XDG `.desktop` entries (including Flatpak exports), groups them into categories, and launches them as normal windows without closing the shell. The graphical shell requires YAD, Xorg/Xinit, and Openbox to be installed already; SGBU does not install YAD or Openbox. If a requirement is missing, it uses the terminal boot menu instead. This is an early desktop-shell foundation, not a complete replacement for all XFCE features. The separate terminal UI (`xmb-ui.sh`) remains the fallback and shows system information, live metrics, clock/date, and basic appearance settings.

* **Multi-Distro Package Handling**
  Detects Arch (`pacman`), Debian/Ubuntu (`apt-get`), or Gentoo (`emerge`) and installs the right package names for each — base tools, Vulkan drivers, and Steam.

* **Vulkan Driver Selection**
  Interactive menu to pick AMD (amdvlk or RADV/mesa), NVIDIA (proprietary or open kernel module), or Intel drivers at install time.

* **Gamepad Support**
  `gamepad_to_keys.py` maps PS3, PS4, PS5, Xbox 360/One/Series, and generic controllers to keyboard keys for menu navigation, with analog-stick D-pad emulation.

* **Bundled Configs (RetroArch / AntiMicroX)**
  If you clone the full repo, the installer automatically deploys:
  * `conf/retroarch` → `~/.config/retroarch` (existing `retroarch.cfg` is backed up, not overwritten silently)
  * `conf/antimicrox` → `~/.config/antimicrox`
  The boot menu then launches RetroArch with that config and AntiMicroX with the bundled controller profile automatically — no manual setup needed. If the `conf` folder isn't found next to the script, this step is skipped with a clear notice instead of failing.

* **PS4 Controller Bluetooth Fix**
  Optional `ps4-fix.sh` reloads the `hid_sony` kernel module and walks you through pairing a DualShock 4 over Bluetooth (fixes touchpad/button issues). The installer asks if you want to run it (Arch-only for now, since it calls `pacman` directly).

* **RetroArch Cores**
  Automatically downloads the latest nightly cores for Linux x86_64.

* **Bluetooth & Autologin**
  Enables and starts Bluetooth (systemd or OpenRC), configures TTY1 autologin, and disables conflicting display managers so the boot menu takes over.

* **Diagnostics**
  Built-in `diagnostic.sh` reports Vulkan/GPU, Steam, Bluetooth, Xorg, RetroArch, AntiMicroX profile, input devices, and init system status — useful for troubleshooting after install.

---

## Prerequisites

* Arch Linux, Debian/Ubuntu, or Gentoo (or a close derivative)
* `sudo` access
* Python 3 with `evdev` (on Arch, install `python-evdev` if it is not available)

---

## Installation

```bash
git clone https://github.com/stuffbymax/Simple-Game-Boot-Utility.git
cd Simple-Game-Boot-Utility
chmod +x SGBU.sh
./SGBU.sh
reboot
```

Run it **from inside the cloned repo** — the installer looks for `conf/` and `ps4-fix.sh` next to itself, so those steps only work if the whole repo is present, not just the script on its own.

After reboot, the graphical XMB shell starts automatically on TTY1. Close it to return to the terminal boot menu and access the remaining game/session actions.

To preview the graphical shell without installing the boot menu, run `bash test_ui.sh` from an X11 desktop. YAD is required. From a text-only terminal, the same command opens the terminal UI preview instead.

The terminal UI accepts appearance overrides with environment variables:

```bash
SGBU_XMB_COLOR=purple SGBU_XMB_ICONS=ascii bash xmb-ui.sh --preview
```

`SGBU_XMB_COLOR` accepts `auto` (monthly colors), `blue`, `purple`, `green`, `red`, or `cyan`. `SGBU_XMB_ICONS` accepts `unicode` or `ascii`. In the terminal UI, select **Settings → Background Color** or **Icon Set** and press Enter to cycle options; changes persist in `~/.config/sgbu/xmb.conf`. Environment variables override the saved choices for that process. The graphical shell currently has its own fixed styling. Hardware sensors and detailed GPU information depend on what the OS and installed drivers expose; unavailable readings display as `N/A` or `Unknown`.

---

## File Locations

| File / Directory                | Purpose                                              |
| -------------------------------- | ----------------------------------------------------- |
| `/usr/local/bin/bootmenu.sh`      | Boot menu action/launcher script                      |
| `/usr/local/bin/sgbu-xmb-ui.sh`   | XMB-style interface, separated from the SGBU core script |
| `/usr/local/bin/sgbu-xmb-desktop.sh` | Graphical XMB application shell                       |
| `/usr/local/bin/sgbu-gyro-sensor.py` | Optional Sony controller gyro reader                 |
| `/usr/local/bin/gamepad_to_keys.py` | Python gamepad-to-keyboard mapper                    |
| `/usr/local/bin/diagnostic.sh`    | System diagnostics script                              |
| `conf/retroarch/`                 | Bundled RetroArch config, deployed to `~/.config/retroarch` |
| `conf/antimicrox/`                | Bundled AntiMicroX profile(s), deployed to `~/.config/antimicrox` |
| `~/.config/retroarch/cores/`      | Downloaded RetroArch cores                             |
| `~/.xinitrc`                      | Generated per-session X startup script                |
| `ps4-fix.sh`                       | Optional DualShock 4 Bluetooth pairing fix (Arch)      |
| `emulators/`                       | Emulator-related assets/configs                        |
| `old/`                             | Archived/deprecated scripts, kept for reference        |

---

## Controller Mapping

* **PS3 / PS4 / PS5**: Cross/X → Enter, Circle → Escape, Square → Backspace, Triangle → Space, D-Pad → Arrows
* **Xbox / Generic**: A → Enter, B → Escape, X → Backspace, Y → Space, D-Pad → Arrows

Mappings can be modified in `gamepad_to_keys.py`. Menu navigation also works via the left analog stick.

---

## Known Issues

* AntiMicroX/RetroArch configs only deploy if you clone the full repo (not if you download a single script file).
* `ps4-fix.sh` currently only runs automatically from `SGBU.sh` on Arch, since it calls `pacman` directly.
* Some settings may not apply automatically depending on your desktop environment — this project is still experimental.

See `todo.md` for planned work.

---

## License

[MIT License](https://raw.githubusercontent.com/stuffbymax/Simple-Game-Boot-Utility/main/LICENSE)

---

## Screenshots
<img width="1909" height="1022" alt="image" src="https://github.com/user-attachments/assets/52badd78-07ba-4eb6-8243-4abd5ffddfcc" />

