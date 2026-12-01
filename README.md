# mchosectl

Unofficial tool to control MCHOSE wireless headsets on Linux, with a KDE Plasma 6 system tray widget.

> [!NOTE]
> This is an unofficial community project. It is not affiliated with, endorsed by or supported by MCHOSE. "MCHOSE" and the model names are trademarks of their respective owner and are used here only to identify the supported hardware.

Shows the battery level of MCHOSE wireless headsets (2.4 GHz dongle) in the Plasma system tray. On the V9 Pro 2 and R9 it also controls the voice prompt volume, the auto power-off time and the equalizer.

Everything runs locally through `hidraw`. It needs no internet connection and no MCHOSE HUB. The protocol was recovered from the official app.

<table>
  <tr>
    <td align="center" width="50%">
      <img src="prints/popup.png" width="380" alt="Widget popup: MCHOSE V9 Pro 2 at 92% on battery, with quick controls for voice prompt volume and equalizer mode">
      <br><sub><b>Popup:</b> battery level and quick controls</sub>
    </td>
    <td align="center" width="50%">
      <img src="prints/settings.png" width="380" alt="Headset settings: voice prompt volume, auto power-off after 45 minutes, and a 10-band equalizer">
      <br><sub><b>Headset settings:</b> voice prompts, auto power-off and 10-band equalizer</sub>
    </td>
  </tr>
</table>

<sub>Screenshots in Brazilian Portuguese; the widget follows the system language.</sub>

## Install

### Arch Linux / CachyOS (recommended)

```bash
cd pkg
makepkg -si
```

Then unplug and replug the dongle and restart Plasma (`systemctl --user restart plasma-plasmashell`).
Remove it with `sudo pacman -R mchosectl`.

| Installed file | Purpose |
|---|---|
| `/usr/bin/mchosectl` | backend script (Python standard library only) |
| `/usr/lib/udev/rules.d/70-mchosectl.rules` | dongle access without root (`uaccess`) |
| `/usr/share/plasma/plasmoids/com.github.mchosectl/` | Plasma widget, with pt_BR translation |
| `/usr/share/icons/hicolor/scalable/apps/mchosectl{,-symbolic}.svg` | widget icon (Fluent, colour) and panel icon (Phosphor, follows the colour scheme) |

`pkg/` holds generated copies of the sources. If you change a file, copy it there and run `updpkgsums` (from `pacman-contrib`) before `makepkg`.

### Other distributions / per-user

```bash
./install.sh              # installs into ~/.local (sudo only for the udev rule)
./install.sh --uninstall
```

Use only one of the two methods.

## Adding it to the system tray

Right-click the tray arrow → **Configure System Tray** → **Entries** → **MCHOSE Headset** → **Always shown**.

<p><img src="prints/tray.png" alt="System tray with the headset icon showing 92"></p>

What the icon does:
- **Headset on:** shows the battery percentage.
- **Headset off:** moves to the hidden part of the tray.
- **Dongle unplugged:** disappears.

Left-click opens the battery details with quick controls (voice prompt volume, EQ mode). Middle-click refreshes.

### Headset settings

Right-click → **Configure…** → **Headset** (or **Headset settings…** in the popup):
- **Voice prompts:** volume from 1 to 16. The V9 Pro 2 cannot turn them off (the on/off command in the MCHOSE app belongs to its speakers; the headset ignores it), so 1 is the quietest. For English prompts instead of Chinese, MCHOSE publishes international firmware on its [update page](https://cdn.mchose.com.cn/OTA/PC/prod/index.html#/?foreign=1) (WebHID, so it needs a Chromium-based browser; flashing firmware is at your own risk).
- **Auto power-off:** after N idle minutes, or never.
- **Equalizer:** pick one of the 3 modes stored in the headset, rename it, adjust the gain of each band, set all bands flat, or restore the mode to factory values. The factory mode names are stored in Chinese; known terms are shown translated (e.g. 官方预设-三角洲 → "Official preset · Delta Force"), and the original name is shown in the tooltip.

These settings are saved in the headset immediately, so they also apply on other devices.

### Notifications

- **Headset on / off:** a notification and the KDE device-added/removed sound. The headset is checked every 5 s; it does not announce this by itself. When it turns off, the dongle usually stays the default audio output, so the "off" sound may only be heard on other speakers. The notification always shows.
- **20%:** a notification with one KDE "battery low" sound.
- **1%:** a critical notification that stays on screen, with the sound played twice.

Polling, thresholds and sounds are configurable (right-click → **Configure…** → **Widget**).

## Command line

```bash
mchosectl                   # "MCHOSE V9 Pro 2: 73% (on battery)"
mchosectl --json            # what the widget reads
mchosectl --settings        # voice prompts, auto power-off and equalizer
mchosectl --voice-volume 1  # quietest voice prompts (1-16; they cannot be turned off)
mchosectl --auto-off 30     # power off after 30 idle minutes (0 = never)
mchosectl --eq-mode 2       # switch to EQ mode 2 (of 3)
mchosectl --eq-gains=3,2,0,0,-1,0,0,1,2,3   # gain per band of the active mode, in dB
mchosectl --eq-reset        # restore the active EQ mode to factory values
mchosectl --eq-name "Games" # rename the active EQ mode (stored in the headset)
mchosectl --settings --cached --json   # last successful read, instantly (used by the widget)
mchosectl --listen          # watch: headset on/off and every report the dongle sends
mchosectl --debug           # print raw bytes sent and received
mchosectl --list            # the dongle's hidraw interfaces
```

Use `--eq-gains=` with the `=`, otherwise a leading negative gain is taken for an option. The number of gains must match the number of bands `--settings` shows.

Settings are only written while the headset is on, and every change is read back to confirm it. Errors in `--json` mode carry a stable `code` (`asleep`, `absent`, `unsupported`, `permission`, `no_response`, `busy`, `io`, `invalid`).

## Supported models

| Model | USB ID | Protocol | Battery | Settings |
|---|---|---|---|---|
| V9 Pro 2 | 3837:6011 | MC | ✓ | ✓ |
| R9 | 3837:6013 | MC | ✓ | ✓ |
| S9 Pro / G9 Pro / V9 / V9 Pro | 291d:385d | BLK | ✓ | – |
| X9 | 3837:6045 | BLK | ✓ | – |
| V9 Turbo / Turbo+ | 3837:600d / 600a | V9 Turbo | ✓ | – |

## MC protocol (V9 Pro 2)

HID report `0x55`, 63 data bytes. Frame: `AA 01 <flags> <len> <type hi> <type lo> <cmd> <body…> <checksum>`. The checksum is 0 when `flags` is 0.

| Function | Read (type `00 01`) | Write (type `00 02`) |
|---|---|---|
| Battery | cmd `0x0B`: `body[0]==0` → asleep; `body[1]` bit 7 = charging, bits 0-6 = % | – |
| Prompt volume | cmd `0x0D`: `body[0]` (1-16) | cmd `0x21` `[vol]` |
| *(speakers only)* | cmd `0x00` state, cmd `0x02` voice on/off: ignored by the V9 Pro 2 | |
| Auto power-off | cmd `0x0E`: minutes, uint16 big-endian | cmd `0x1A` `[hi, lo]` (0 = never) |
| EQ active mode | cmd `0x0C`: `body[0]` (0-2) | cmd `0x01` `[mode]` |
| EQ mode name | cmd `0x05` `[mode]`: `[mode, utf-8 name, 0]` | cmd `0x18` `[mode, utf-8 name]` (max 54 bytes) |
| EQ bands | cmd `0x04` `[mode, what]`: `[mode, what, count, (packet), values…]` | gains: cmd `0x12` `[mode, n, int16 gain×10 …]` |
| EQ restore | – | cmd `0x19` `[mode]` |

`what` for EQ reads: `254` frequencies (uint16 Hz), `253` gains (int16, ×10 dB, −12…+12), `252` Q (×10), `251` filter types (0 peaking, 1 high-pass, 2 low-pass, 3 low-shelf, 4 high-shelf), `250` enabled flags.

Each question takes about 120 ms over the radio link, so mode names and band frequencies are remembered in `$XDG_RUNTIME_DIR` and a normal read only asks for prompt volume, auto power-off, active mode and gains (~0.5 s).

The headset also reports its battery on its own: type `00 04`, cmd `0x22`, same body as the read. It does not announce power on/off; that is detected by polling the battery (the MCHOSE app does the same).

## Translations

Translatable strings use KDE's `i18n()`.
- Template: `po/plasma_applet_com.github.mchosectl.pot`
- Brazilian Portuguese: `po/pt_BR.po`

The package compiles them with `msgfmt`. A precompiled copy lives in `contents/locale/` for `install.sh`.

## Troubleshooting

- **"permission denied":** the udev rule is not active yet. Replug the dongle.
- **"no response":** run `mchosectl --debug` and look at the bytes.
- **The widget does not load:** `journalctl --user -b | grep -i mchose`.

## Upgrading from `mchose-battery`

Earlier versions of this project were called `mchose-battery`, and the widget id was `com.github.mchosebattery`.
- **pacman:** the package declares `conflicts=('mchose-headset-battery')`, so pacman offers to replace the old package.
- **`install.sh`:** removes the old command, widget and udev rule on its own.

After upgrading, add the widget to the tray again.

## License

MIT. See `LICENSE`.

Icons are also MIT licensed (see `icons/LICENSE-ICONS.md`):
- `mchosectl.svg`: "Headphones" (Color) from [Fluent UI System Icons](https://github.com/microsoft/fluentui-system-icons), © Microsoft Corporation.
- `mchosectl-symbolic.svg`: "Headset" (Fill) from [Phosphor Icons](https://github.com/phosphor-icons/core), © Phosphor Icons, recoloured for the KDE colour scheme.
