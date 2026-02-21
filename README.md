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

Kiosk and deployment settings are stored separately in `setup.json` at the install path (typically `/opt/weatherbox/setup.json`). This file is created by `script/initial_setup.rb` during kiosk provisioning. Keys are flat (no nesting).

| Setting | Type | Default | Description |
|---------|------|---------|-------------|
| `display_output` | String | `"auto"` | xrandr output name (e.g., `"HDMI-1"`). `"auto"` detects the first connected output. |
| `rotation` | String | `"normal"` | Display rotation: `"normal"`, `"left"`, `"right"`, or `"inverted"`. |
| `url` | String | `"http://localhost:3000"` | URL that Firefox opens in kiosk mode. |
| `install_path` | String | `"/opt/weatherbox"` | Application install directory on the kiosk device. |
| `kiosk_user` | String | `"weatherbox-kiosk"` | System user that runs the X display session. |
| `app_user` | String | `"weatherbox"` | System user that runs the Rails application. |
| `reboot_time` | String | `"03:00"` | Time for unattended-upgrade conditional reboot (24h format). |

Example `setup.json`:

```json
{
  "display_output": "HDMI-1",
  "rotation": "left",
  "url": "http://localhost:3000",
  "install_path": "/opt/weatherbox",
  "kiosk_user": "weatherbox-kiosk",
  "app_user": "weatherbox",
  "reboot_time": "03:00"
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

The application can be deployed via systemd or Docker on a Debian Linux server. It serves both the backend API and the frontend from a single Rails process.

### systemd

```ini
[Unit]
Description=WeatherBox
After=network.target

[Service]
Type=simple
User=weatherbox
WorkingDirectory=/opt/weatherbox
ExecStart=/usr/local/bin/bundle exec puma -C config/puma.rb
Restart=always

[Install]
WantedBy=multi-user.target
```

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

### Kiosk Deployment (Debian 13)

An automated setup script converts a fresh Debian 13 install (with SSH configured) into a dedicated WeatherBox kiosk. No desktop environment is required beforehand.

**Prerequisites:**

- Fresh Debian 13 ("Trixie") installation with SSH access
- Internet connectivity
- Root access

**Setup:**

1. Get the code onto the machine (e.g., `git clone` or `scp`).
2. Optionally pre-configure `setup.json` at the install path (see Kiosk Configuration above). Any missing values will be prompted interactively.
3. Run the setup script:

```bash
# Full setup (Rails app + X11 + Firefox kiosk display on one machine)
sudo script/initial_setup.sh

# Server only (Rails/Puma service, no display components)
sudo script/initial_setup.sh --server-only

# Kiosk only (X11 + Firefox display, no Rails app; prompts for server URL)
sudo script/initial_setup.sh --kiosk-only
```

The bootstrap shim installs Ruby if needed, then runs `initial_setup.rb`. The three modes allow flexible deployment: run everything on a single machine (default), or split the server and display across separate devices using `--server-only` and `--kiosk-only`.

The script is idempotent and safe to re-run.

**Managing the kiosk:**

```bash
# Start/stop the kiosk display
sudo systemctl start weatherbox-kiosk
sudo systemctl stop weatherbox-kiosk

# Switch between kiosk (Firefox fullscreen) and MATE desktop
sudo /opt/weatherbox/script/kiosk-switch.sh kiosk
sudo /opt/weatherbox/script/kiosk-switch.sh mate
sudo /opt/weatherbox/script/kiosk-switch.sh status

# View application logs (stored in volatile journal)
journalctl -u weatherbox -f
journalctl -u weatherbox-kiosk -f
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
