# WeatherBox

A wall-mounted kiosk display application that shows weather, maps, and calendar information. Built with Ruby on Rails and Web Components.

## Features

- **Weather Panel** - Current conditions, 24-hour hourly forecast, and 10-day daily forecast using the [Open-Meteo API](https://open-meteo.com/) (free, no API key required). Supports multiple locations with condensed views for additional locations.
- **Map Panel** - Embedded map centered on your location. Uses OpenStreetMap by default; supports Google Maps with traffic overlay when an API key is provided.
- **Calendar & Clock Panel** - Live clock with configurable world clocks for multiple timezones, monthly calendar view, and Google Calendar integration showing upcoming events for the next 7 days with event colors.
- **Multi-panel Layout** - Toggle panels via the tab bar. Multiple panels tile vertically with draggable resize handles. Touch-friendly with 44px minimum tap targets.
- **Dark Theme** - Optimized for 1080p portrait-mode displays.

## Requirements

- Ruby 3.3+ (see `.ruby-version`)
- Bundler 2.7+
- SQLite3
- Internet access (for weather API and map tiles)

## Quick Start

```bash
bundle install
bin/rails server
```

Open `http://localhost:3000` in a browser. On first run, a `settings.json` file is created in the project root with default values.

## Configuration (settings.json)

All user preferences are stored in `settings.json` at the project root. This file is auto-created with defaults on first run.

Settings are grouped into four top-level keys: `global`, `weather`, `map`, and `calendar`.

**Global** (`global`)

| Setting | Type | Default | Description |
|---------|------|---------|-------------|
| `location.name` | String | `"Seattle, WA"` | Display name for the primary location |
| `location.latitude` | Float | `47.6062` | Latitude of the primary location |
| `location.longitude` | Float | `-122.3321` | Longitude of the primary location |

**Weather** (`weather`)

| Setting | Type | Default | Description |
|---------|------|---------|-------------|
| `additional_locations` | Array | 2 cities | Additional locations shown in condensed format. Each has `name`, `latitude`, `longitude`. |
| `update_interval_minutes` | Integer | `30` | How often to refresh weather data from the API (in minutes). |
| `temperature_unit` | String | `"fahrenheit"` | Temperature unit: `"fahrenheit"` or `"celsius"`. |

**Map** (`map`)

| Setting | Type | Default | Description |
|---------|------|---------|-------------|
| `google_maps_api_key` | String | `null` | Google Maps API key. When set, enables Google Maps with traffic overlay. When null, falls back to OpenStreetMap. |
| `zoom` | Integer | `10` | Default zoom level for the map (1-20). |

**Calendar** (`calendar`)

| Setting | Type | Default | Description |
|---------|------|---------|-------------|
| `world_clocks` | Array | NYC, London, Tokyo | Timezones for the world clock display. Each has `label` and `timezone` (IANA timezone name). |
| `google_calendar_id` | String | `null` | Google Calendar ID (typically the calendar's email address). Required for event display. |
| `google_calendar_api_key` | String | `null` | API key for accessing public Google Calendars. |
| `google_service_account_file` | String | `null` | Path to a service account credentials JSON file for private calendar access. |
| `update_interval_minutes` | Integer | `5` | How often to refresh calendar event data (in minutes). |

Example `settings.json`:

```json
{
  "global": {
    "location": {
      "name": "Portland, OR",
      "latitude": 45.5152,
      "longitude": -122.6784
    }
  },
  "weather": {
    "additional_locations": [
      { "name": "San Francisco, CA", "latitude": 37.7749, "longitude": -122.4194 }
    ],
    "update_interval_minutes": 15,
    "temperature_unit": "fahrenheit"
  },
  "map": {
    "google_maps_api_key": null,
    "zoom": 11
  },
  "calendar": {
    "world_clocks": [
      { "label": "NYC", "timezone": "America/New_York" },
      { "label": "London", "timezone": "Europe/London" }
    ],
    "google_calendar_id": null,
    "google_calendar_api_key": null,
    "google_service_account_file": null,
    "update_interval_minutes": 5
  }
}
```

### Kiosk Configuration (setup.json)

Kiosk and deployment settings are stored separately in `setup.json` in the project root of the clone that the setup script runs from. `script/initial_setup.rb` creates this file and fills in missing values. Keys are flat (no nesting). The file holds the VNC password, so the script gives it mode `0600`.

The install path (the clone's location) and the service user (the clone's owner, which also runs the display session) are fixed, not configured.

| Setting | Type | Default | Description |
|---------|------|---------|-------------|
| `display_output` | String | `"auto"` | DRM connector name (e.g., `"HDMI-A-1"`). `"auto"` uses the first connected output. |
| `rotation` | String | `"normal"` | Display rotation: `"normal"`, `"left"`, `"right"`, or `"inverted"`. |
| `touch_calibration_matrix` | String | unset | Optional libinput calibration matrix for the touchscreen (six numbers, e.g. `"0 1 0 -1 0 1"`). Leave unset; the compositor already rotates touch input with the display. |
| `url` | String | `"http://localhost"` | URL that Firefox opens in kiosk mode. A kiosk browser on the same machine uses plain HTTP, which the server serves to loopback clients without redirecting to HTTPS, so the kiosk never needs the CA. The default includes the port when `http_port` is not 80. |
| `reboot_time` | String | `"03:00"` | Time for unattended-upgrade conditional reboot (24h format). |
| `tls_cert_file` | String | `"/etc/weatherbox/tls/server.crt"` | PEM certificate that Puma serves, and that wayvnc uses for TLS. Required in every mode. |
| `tls_key_file` | String | `"/etc/weatherbox/tls/server.key"` | PEM private key for the certificate. Required in every mode. |
| `tls_port` | Integer | `443` | HTTPS listener port. |
| `http_port` | Integer | `80` | Plain HTTP listener port. Requests are redirected to HTTPS, except those from the machine itself (loopback). |
| `vnc_address` | String | `"0.0.0.0"` | Address that wayvnc listens on. Use `"127.0.0.1"` to allow local connections only. |
| `vnc_port` | Integer | `5900` | Port that wayvnc listens on. |
| `vnc_username` | String | The clone owner | VNC username. |
| `vnc_password` | String | Prompted | VNC password. If left blank, or when the script runs non-interactively, the script generates a random password and stores it here. |

Example `setup.json`:

```json
{
  "display_output": "HDMI-A-1",
  "rotation": "left",
  "url": "http://localhost",
  "reboot_time": "03:00",
  "tls_cert_file": "/etc/weatherbox/tls/server.crt",
  "tls_key_file": "/etc/weatherbox/tls/server.key",
  "tls_port": 443,
  "http_port": 80,
  "vnc_address": "0.0.0.0",
  "vnc_port": 5900,
  "vnc_username": "pi",
  "vnc_password": "change-me"
}
```

## API Endpoints

| Method | Path | Description |
|--------|------|-------------|
| `GET` | `/api/settings` | Returns current settings |
| `PATCH` | `/api/settings` | Updates settings (accepts JSON body) |
| `GET` | `/api/weather` | Returns weather data for all configured locations |
| `GET` | `/api/calendar` | Returns upcoming Google Calendar events for the next 7 days |
| `GET` | `/up` | Health check endpoint |

## Google Calendar Setup

Two authentication modes are supported. Choose whichever fits your use case.

### Public Calendar (API Key)

1. Go to the [Google Cloud Console](https://console.cloud.google.com/) and create a project (or use an existing one).
2. Enable the **Google Calendar API** under APIs & Services.
3. Create an **API key** under Credentials.
4. Make sure the calendar you want to display is set to **public** in Google Calendar sharing settings.
5. Set `calendar.google_calendar_api_key` and `calendar.google_calendar_id` in `settings.json`.

### Private Calendar (Service Account)

1. Go to the [Google Cloud Console](https://console.cloud.google.com/) and create a project (or use an existing one).
2. Enable the **Google Calendar API** under APIs & Services.
3. Create a **Service Account** under Credentials and download the JSON key file.
4. In Google Calendar, share the target calendar with the service account's email address (grant "See all event details" permission).
5. Set `calendar.google_service_account_file` to the path of the JSON key file and `calendar.google_calendar_id` in `settings.json`.

## Running Tests

```bash
bin/rails test
```

## Architecture

- **Backend**: Ruby on Rails 8.0 with Propshaft asset pipeline
- **Frontend**: Vanilla Web Components + [Shoelace](https://shoelace.style/) component library (loaded from CDN)
- **Weather Data**: [Open-Meteo API](https://open-meteo.com/) - free, no registration needed
- **Maps**: OpenStreetMap (default) or Google Maps Embed API (with key)
- **Storage**: SQLite3 for Rails internals; `settings.json` for user configuration

## Deployment

The application serves both the backend API and the frontend from a single Puma process. Deploy it with the setup script, which installs a systemd service, or with Docker.

### systemd (setup script)

`script/initial_setup.sh` installs the `weatherbox` systemd service. See [Kiosk Deployment](#kiosk-deployment) for prerequisites and modes. The script does the following:

- Runs in place from the git clone that contains it. Nothing is copied elsewhere.
- Pulls the latest code first, as the clone's owner, so that git uses that account's SSH key (for example, a GitHub deploy key). Pass `--pull=no` to skip the pull. If the pull fails, setup continues with the code already present.
- Runs the service as the clone's owner, with the `CAP_NET_BIND_SERVICE` capability so that it can bind ports 80 and 443. The clone must belong to a login account, not root.
- Installs gems into `vendor/bundle` (Bundler deployment mode, without the `development` and `test` groups), prepares the database, and precompiles assets.
- Starts Puma with TLS: HTTPS on port 443, and plain HTTP on port 80, which redirects to HTTPS. Requests from the machine itself (loopback) are served over plain HTTP instead.
- Opens both ports in `ufw` if it is active.

**TLS certificate:** Provide your own certificate and private key; the script never generates them. Every mode needs them: Puma serves them in the server and full modes, and wayvnc uses them in the kiosk and full modes. By default, the script expects them at `/etc/weatherbox/tls/server.crt` and `/etc/weatherbox/tls/server.key`. It creates `/etc/weatherbox/tls/` if needed, prompts for both paths, and stops before installing anything if either file is missing. It then gives the files to the service user, with mode `0600` for the key and `0644` for the certificate. To change the paths or ports, edit the `tls_*` and `http_port` keys in `setup.json` (see [Kiosk Configuration](#kiosk-configuration-setupjson)).

Clients must trust the certificate authority (CA) that signed the certificate. Add your CA to each client's trust store. Firefox keeps its own certificate store, separate from the operating system's, so import the CA into Firefox as well. A kiosk on the same machine as the server uses plain HTTP and does not need the CA. HSTS is per host, so if a browser on the device ever visits `https://localhost`, it will force HTTPS for `http://localhost` afterwards until its HSTS state is cleared.

**Updating:** Re-run the script with the same mode, for example `sudo script/initial_setup.sh --server-only`. It pulls the latest code, updates gems, runs database migrations, precompiles assets, and restarts the service.

### Docker

```dockerfile
FROM ruby:3.3
WORKDIR /app
COPY Gemfile Gemfile.lock ./
RUN bundle install
COPY . .
EXPOSE 3000
CMD ["bundle", "exec", "puma", "-C", "config/puma.rb"]
```

The image sets no TLS variables, so Puma serves plain HTTP on port 3000.

### Kiosk Deployment

An automated setup script converts a fresh Debian 13 or Raspberry Pi OS Lite install (with SSH configured) into a dedicated WeatherBox kiosk. No desktop environment is required beforehand. The target is a device with an HDMI display and an optional USB touchscreen.

**Prerequisites:**

- Fresh Debian 13 ("Trixie") or Raspberry Pi OS Lite (Trixie-based, 64-bit) installation with SSH access
- Internet connectivity
- Root access through `sudo`
- A login account (not root) whose SSH key can pull the repository, such as a GitHub deploy key
- A TLS certificate and key, in every mode (see [systemd (setup script)](#systemd-setup-script)). Kiosk-only mode needs them for wayvnc.

**Setup:**

1. As the login account, clone the repository (for example, `git clone git@github.com:lyjia/weatherbox.git`). Do not clone with `sudo`.
2. Optionally pre-configure `setup.json` in the clone (see Kiosk Configuration above). Any missing values will be prompted interactively.
3. Place the TLS certificate and key at the paths in `setup.json`, or at the defaults.
4. From the clone, run the setup script:

```bash
# Full setup (Rails app + labwc + Firefox kiosk display on one machine)
sudo script/initial_setup.sh

# Server only (Rails/Puma service, no display components)
sudo script/initial_setup.sh --server-only

# Kiosk only (labwc + Firefox display, no Rails app; prompts for server URL)
sudo script/initial_setup.sh --kiosk-only
```

The bootstrap shim installs Ruby and git if needed, pulls the latest code (unless `--pull=no`), then runs `initial_setup.rb`. The three modes allow flexible deployment: run everything on a single machine (default), or split the server and display across separate devices using `--server-only` and `--kiosk-only`.

The script is idempotent and safe to re-run. A kiosk-only device that opens a remote server's HTTPS URL needs your CA in its Firefox, as described above.

**Display session:**

- The display runs the [labwc](https://labwc.github.io/) Wayland compositor, started by systemd on `tty7` as the clone owner. No display manager is used; the script disables any that are installed.
- The script adds the clone owner to the `video`, `render`, and `input` groups, for access to the GPU, the touchscreen, and the keyboard.
- There are two sessions, each a systemd unit with its own labwc configuration under `/etc/weatherbox/labwc/<mode>/`, rendered from the templates in `etc/labwc/`:
    - **Kiosk** (`weatherbox-kiosk`): Firefox ESR in kiosk mode as labwc's primary client (`labwc -S`). If Firefox exits or crashes, the compositor exits with it and systemd restarts the whole session. Enabled at boot.
    - **Desktop** (`weatherbox-desktop`): a maintenance session with a panel (Waybar) and a right-click menu with a terminal (foot), a browser, and **Exit session**.
- The sessions conflict with each other, so only one runs at a time. Switch between them with `script/kiosk-switch.sh kiosk|desktop|status`.
- The display stays on. Nothing in the session blanks the screen or turns it off when idle.
- To change the output, rotation, or URL, edit `setup.json` and re-run the script, which re-renders the labwc configuration.

**Touchscreen orientation:** The compositor rotates touch input together with the display, so no calibration is needed for a rotated panel. After first boot, tap each corner of the screen and check that the touch lands under your finger. If it does not, set `touch_calibration_matrix` in `setup.json` (for example `"0 1 0 -1 0 1"` or `"0 -1 1 1 0 0"` for a 90-degree correction, `"-1 0 1 0 -1 1"` for 180 degrees) and re-run the script.

**Remote viewing (VNC):** Each session runs [wayvnc](https://github.com/any1/wayvnc), which shares the live display on `vnc_address`:`vnc_port` (by default, all addresses on port 5900). The script writes its configuration to `~/.config/wayvnc/config` for the clone owner, with mode `0600`, and opens `vnc_port` in `ufw` if it is active. Clients sign in with `vnc_username` and `vnc_password`.

Raspberry Pi OS ships wayvnc with its own system services (`wayvnc.service` and `wayvnc-control.service`, the VNC feature behind `raspi-config`), which bind port 5900 and use Pi account logins. The script stops and disables them so that the per-session wayvnc can use the port and the settings above. Turning VNC back on in `raspi-config` re-enables them and conflicts with this setup.

- **TigerVNC and Remmina** connect with TLS (VeNCrypt), using the TLS certificate and key above. Make the client trust your CA.
- **RealVNC Viewer and other legacy clients** use plain VNC password authentication, which wayvnc allows only through its `allow_broken_crypto` option. That option needs wayvnc 0.10.0 or later. Raspberry Pi OS Trixie ships wayvnc 0.10.2, so legacy clients work there. Debian 13 ships wayvnc 0.9.1, so on plain Debian the script leaves the option out and legacy clients cannot connect. After upgrading wayvnc, re-run the script to enable it. Legacy VNC authentication uses only the first 8 characters of the password and does not encrypt the session, so use it only on a trusted network.

**Remote desktop (RDP):** RDP access is possible through xrdp's VNC backend, which connects to wayvnc as a legacy VNC client. This approach is documented but untested, and it needs wayvnc 0.10.0 or later (see above).

1. Install xrdp: `sudo apt install xrdp`.
2. Add a VNC section to `/etc/xrdp/xrdp.ini`, with your `vnc_port`:

```ini
[WeatherBox]
name=WeatherBox
lib=libvnc.so
ip=127.0.0.1
port=5900
username=na
password=ask
```

3. Restart xrdp (`sudo systemctl restart xrdp`), connect with an RDP client, choose **WeatherBox**, and enter the VNC password.

**Managing the kiosk:**

```bash
# Start/stop the kiosk display
sudo systemctl start weatherbox-kiosk
sudo systemctl stop weatherbox-kiosk

# Switch between kiosk (Firefox fullscreen) and labwc desktop (run from the clone)
sudo script/kiosk-switch.sh kiosk
sudo script/kiosk-switch.sh desktop
sudo script/kiosk-switch.sh status

# View logs (stored in volatile journal)
journalctl -u weatherbox -f
journalctl -u weatherbox-kiosk -f
journalctl -u weatherbox-desktop -f
```

### Building an Unattended-Install Debian 13 Image

The `etc/debian-unattended/` directory contains files for creating a preseeded Debian 13 ISO that installs hands-free. This produces a minimal Debian system with SSH access, ready for `initial_setup.sh`.

Note: to run this you will want to acquire the full DVD image at https://gemmei.ftp.acc.umu.se/debian-cd/current/amd64/iso-dvd/debian-13.3.0-amd64-DVD-1.iso . You can probably use netinst or similar, but I havent tested -- but the full installer eliminates any need for network connectivity during install.

Note 2: if you are on Windows, you can run these commands from WSL.

**Files:**

- `preseed.cfg` — Debian preseed answers (locale, partitioning, user account, SSH key injection). Edit the `CHANGEME` and `PASTE_YOUR_SSH_PUBLIC_KEY_HERE` placeholders before use; see the comment block at the top of the file for details.
- `repack_iso.sh` — Extracts a stock Debian ISO, injects the preseed, patches the BIOS/UEFI boot configs for automatic installation, and rebuilds the ISO.

**Steps (from WSL):**

1. Install the dependency:

```bash
sudo apt install xorriso
```

2. Copy `preseed.cfg` and `repack_iso.sh` to the same directory as your Debian Trixie ISO (or copy the ISO into WSL):

```bash
cd /mnt/c/Users/you/Downloads
cp /path/to/etc/debian-unattended/preseed.cfg .
cp /path/to/etc/debian-unattended/repack_iso.sh .
```

3. Run the repack script:

```bash
./repack_iso.sh debian-testing-amd64-DVD-1.iso preseed.cfg
```

4. The script produces `debian-trixie-preseeded.iso` in the same directory. Write it to an SD card or USB drive using [Rufus](https://rufus.ie/) (select **DD image** mode, not ISO mode) or [balenaEtcher](https://etcher.balena.io/).

5. Boot the target device from the media. The installer runs unattended and reboots into a minimal Debian system with SSH enabled. Then proceed with `initial_setup.sh` above.

**Alternative: adding preseed to an existing install disk**

If you already have a Debian installer on a microSD card or USB drive (e.g., written by Rufus in ISO mode), you can add the preseed file directly without repacking:

1. Open the drive in Windows Explorer and copy `preseed.cfg` to the root of the partition (alongside `isolinux/`, `boot/`, etc.).

2. At the Debian installer boot menu, press **Tab** (BIOS/ISOLINUX) or **e** (UEFI/GRUB) to edit the boot entry. Append the following to the kernel command line:

```
auto=true priority=critical preseed/file=/cdrom/preseed.cfg
```

3. Press **Enter** (BIOS) or **Ctrl+X** (UEFI) to boot. The installer will proceed unattended using the preseed answers.

This approach avoids the repack step but requires the one-time manual edit at the boot prompt.
