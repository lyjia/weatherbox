#!/usr/bin/env ruby
# frozen_string_literal: true

# WeatherBox Initial Setup Script
#
# Converts a fresh Debian 13 or Raspberry Pi OS Lite (Trixie) install (with
# SSH configured) into a fully operational WeatherBox kiosk. Runs in place from
# the git clone it lives in, and the server runs as the owner of that clone.
# Idempotent: safe to re-run at any time, which is also how updates are applied.
#
# Usage: sudo script/initial_setup.sh [--pull=yes|no] [--server-only | --kiosk-only]
#    or: sudo ruby script/initial_setup.rb [--server-only | --kiosk-only]
#
# The shell shim pulls the latest code before running this script.
#
# Modes:
#   (default)       Full setup: Rails app + labwc (Wayland) + Firefox kiosk display
#   --server-only   Rails server only: no display components
#   --kiosk-only    Kiosk display only: no Rails app. Prompts for server URL.

require "json"
require "fileutils"
require "open3"
require "digest"
require "etc"
require "erb"
require "shellwords"
require "securerandom"
require "io/console"
require_relative "../lib/weatherbox/tls_env"

MODE = if ARGV.include?("--server-only")
         :server
       elsif ARGV.include?("--kiosk-only")
         :kiosk
       else
         :full
       end

def setup_server?
  MODE == :full || MODE == :server
end

def setup_kiosk?
  MODE == :full || MODE == :kiosk
end

# -- Constants ----------------------------------------------------------------

SCRIPT_DIR         = File.expand_path(File.dirname(__FILE__))
PROJECT_DIR        = File.expand_path("..", SCRIPT_DIR)
SETTINGS_FILE      = File.join(PROJECT_DIR, "setup.json")
ENV_FILE           = File.join(PROJECT_DIR, ".env")
GEMFILE_LOCK       = File.join(PROJECT_DIR, "Gemfile.lock")
# Gemfile groups that the server does not install.
BUNDLE_WITHOUT_GROUPS = "development test"
MIN_RUBY_VERSION   = "3.3"

# The server runs as the owner of the clone: the login account whose SSH key
# is the GitHub deploy key used to pull updates.
PROJECT_OWNER_UID  = File.stat(PROJECT_DIR).uid
SERVICE_USER       = Etc.getpwuid(PROJECT_OWNER_UID).name

# Keys that earlier versions stored in setup.json. install_path and app_user
# are now derived; kiosk_user was never read.
OBSOLETE_SETTINGS  = %w[install_path app_user kiosk_user].freeze

PERMISSION_BITS    = 0o7777
ENV_FILE_MODE      = 0o600
# setup.json holds the VNC password, so only its owner may read it.
SETTINGS_FILE_MODE = 0o600
CONFIG_FILE_MODE   = 0o644
EXECUTABLE_MODE    = 0o755

ETC_DIR            = "/etc/weatherbox"

# TLS certificate and key are supplied by the user; the installer never creates
# them. Ports default to the values Puma uses (lib/weatherbox/tls_env.rb).
TLS_DIR               = File.join(ETC_DIR, "tls")
DEFAULT_TLS_CERT_FILE = File.join(TLS_DIR, "server.crt")
DEFAULT_TLS_KEY_FILE  = File.join(TLS_DIR, "server.key")
TLS_CERT_MODE         = 0o644
TLS_KEY_MODE          = 0o600

LOCALHOST          = "localhost"
HTTP_SCHEME        = "http"
HTTPS_SCHEME       = "https"
HEALTH_CHECK_PATH  = "/up"
UFW_ACTIVE_PATTERN = /^Status: active/

BASE_PACKAGES      = %w[
  jq curl ruby git
  unattended-upgrades apt-listchanges
].freeze

# libssl-dev and pkg-config let Puma's native extension build with OpenSSL;
# without them, ssl_bind fails at runtime.
SERVER_PACKAGES    = %w[
  build-essential libsqlite3-dev libffi-dev libyaml-dev
  libssl-dev pkg-config
  ruby-dev
].freeze

# kbd provides chvt, which brings the display VT to the foreground.
KIOSK_PACKAGES     = %w[
  labwc wayvnc wlr-randr
  firefox-esr
  foot waybar
  kbd
].freeze

DISPLAY_MANAGERS   = %w[gdm gdm3 lightdm sddm].freeze

# -- Display session (labwc on Wayland) ---------------------------------------

# The display session runs as the clone owner. These groups grant access to
# the GPU (video, render) and to the touchscreen and keyboard (input).
SESSION_GROUPS        = %w[video render input].freeze

# Two labwc sessions share tty7; each has its own systemd unit and config
# directory. The kiosk runs Firefox fullscreen; the desktop is for maintenance.
KIOSK_DISPLAY_MODE    = "kiosk"
DESKTOP_DISPLAY_MODE  = "desktop"
DISPLAY_MODES         = [KIOSK_DISPLAY_MODE, DESKTOP_DISPLAY_MODE].freeze
# The kiosk always comes back; the desktop stays down after the user exits it.
DISPLAY_RESTART_POLICY = { KIOSK_DISPLAY_MODE => "always", DESKTOP_DISPLAY_MODE => "on-failure" }.freeze
DISPLAY_VT            = 7
DISPLAY_TTY           = "tty#{DISPLAY_VT}"
# Delay before systemd restarts a session, and before autostart restarts
# Firefox or wayvnc.
RESTART_DELAY_SECONDS = 3
# How long the kiosk waits for the server's health check before opening Firefox.
SERVER_WAIT_SECONDS   = 60

LABWC_TEMPLATE_DIR    = File.join(PROJECT_DIR, "etc", "labwc")
LABWC_CONFIG_DIR      = File.join(ETC_DIR, "labwc")
LABWC_RC_FILE         = "rc.xml"
LABWC_AUTOSTART_FILE  = "autostart"
LABWC_MENU_FILE       = "menu.xml"
# Kiosk primary client script, run through labwc -S so the compositor exits with it.
LABWC_SESSION_FILE    = "session"
TEMPLATE_EXTENSION    = ".erb"

# wayvnc config, relative to the session user's home directory. It holds the
# VNC password, so only its owner may read it.
WAYVNC_CONFIG_RELATIVE = ".config/wayvnc/config"
# Raspberry Pi OS ships wayvnc with system services that bind port 5900 and
# attach to the active session (the raspi-config VNC feature). They conflict
# with the per-session wayvnc configured here, so they are disabled.
STOCK_WAYVNC_UNITS     = %w[wayvnc.service wayvnc-control.service].freeze
WAYVNC_CONFIG_MODE     = 0o600
DEFAULT_VNC_ADDRESS    = "0.0.0.0"
DEFAULT_VNC_PORT       = 5900
# Random bytes in a generated VNC password (base64-encoded to 24 characters).
VNC_PASSWORD_BYTES     = 18
# wayvnc added allow_broken_crypto (legacy VNC password authentication) in
# 0.10.0. Older versions, including Debian 13's 0.9.1, refuse to start when the
# config contains a key they do not know.
WAYVNC_BROKEN_CRYPTO_MIN_VERSION = "0.10.0"

AUTO_DISPLAY_OUTPUT   = "auto"
DEFAULT_ROTATION      = "normal"

# Rotation names follow xrandr: "left" rotates the picture counter-clockwise.
# wlroots output transforms use the same direction, so "left" maps to 90.
#
# Touch input mapped to an output is rotated by the compositor together with
# the output transform. Adding a libinput calibration matrix on top of that
# rotates touch twice (observed on Raspberry Pi OS with labwc 0.20: touches
# landed 180 degrees from the finger). The optional touch_calibration_matrix
# setting therefore exists only for panels that need an explicit correction.
# The matrix "a b c d e f" maps normalized (x, y) to (a*x + b*y + c, d*x + e*y + f).
ROTATION_TRANSFORMS = {
  "normal"   => "normal",
  "left"     => "90",
  "right"    => "270",
  "inverted" => "180"
}.freeze
TOUCH_CALIBRATION_SETTING = "touch_calibration_matrix"
ROTATION_VALUES = ROTATION_TRANSFORMS.keys.freeze

# -- Helpers ------------------------------------------------------------------

def log(phase, message)
  puts "[#{phase}] #{message}"
end

def ok(phase, message)
  puts "[#{phase}] [OK] #{message}"
end

def skip(phase, message)
  puts "[#{phase}] [SKIP] #{message}"
end

def bail(message)
  $stderr.puts "[FATAL] #{message}"
  exit 1
end

def run(cmd, phase: "EXEC", abort_on_fail: true)
  log(phase, "Running: #{cmd}")
  stdout, stderr, status = Open3.capture3(cmd)
  unless status.success?
    msg = "Command failed (exit #{status.exitstatus}): #{cmd}\n#{stderr}"
    abort_on_fail ? bail(msg) : log(phase, msg)
  end
  stdout.strip
end

def run_as(user, cmd, phase: "EXEC")
  run("su - #{user} -s /bin/bash -c '#{cmd}'", phase: phase)
end

def interactive?
  $stdin.tty?
end

def prompt(question, default: nil)
  return default unless interactive?

  print "#{question}"
  print " [#{default}]" if default
  print ": "
  answer = $stdin.gets&.strip
  answer.nil? || answer.empty? ? default : answer
end

# Prompt without echoing the answer. Returns nil when not interactive.
def prompt_secret(question)
  return nil unless interactive?

  print "#{question}: "
  answer = $stdin.noecho(&:gets)
  puts
  answer&.strip
end

def prompt_choice(question, choices, phase: "PROMPT")
  unless interactive?
    log(phase, "Non-interactive mode, using first option: #{choices.first}")
    return choices.first
  end

  puts question
  choices.each_with_index { |c, i| puts "  #{i + 1}) #{c}" }
  loop do
    print "Selection [1]: "
    answer = $stdin.gets&.strip
    idx = answer.nil? || answer.empty? ? 0 : answer.to_i - 1
    return choices[idx] if idx >= 0 && idx < choices.length

    puts "Invalid selection. Try again."
  end
end

def package_installed?(name)
  system("dpkg -s #{name} > /dev/null 2>&1")
end

def service_enabled?(name)
  system("systemctl is-enabled #{name} > /dev/null 2>&1")
end

def service_active?(name)
  system("systemctl is-active #{name} > /dev/null 2>&1")
end

# Write a file only if its content has changed. Returns true if written.
def ensure_file(path, content, owner: nil, mode: nil, phase: "FILE")
  if File.exist?(path) && Digest::SHA256.hexdigest(File.read(path)) == Digest::SHA256.hexdigest(content)
    skip(phase, "#{path} (unchanged)")
    return false
  end

  FileUtils.mkdir_p(File.dirname(path))
  File.write(path, content)
  FileUtils.chown(owner, owner, path) if owner
  FileUtils.chmod(mode, path) if mode
  ok(phase, path)
  true
end

# Set a file's mode, and optionally its owner (with that user's primary group),
# only when they differ from the current values.
def ensure_permissions(path, mode:, owner: nil, phase: "FILE")
  stat = File.stat(path)
  user = owner && Etc.getpwnam(owner)
  owner_matches = user.nil? || (stat.uid == user.uid && stat.gid == user.gid)
  if owner_matches && (stat.mode & PERMISSION_BITS) == mode
    skip(phase, "#{path} permissions (unchanged)")
    return
  end

  File.chown(user.uid, user.gid, path) if user
  File.chmod(mode, path)
  ok(phase, format("%s (mode %04o%s)", path, mode, owner ? ", owner #{owner}" : ""))
end

# Bundler version recorded in the BUNDLED WITH section of Gemfile.lock.
def locked_bundler_version
  File.read(GEMFILE_LOCK)[/^BUNDLED WITH\n\s+(\S+)/, 1] ||
    bail("Cannot find the BUNDLED WITH version in #{GEMFILE_LOCK}.")
end

# Absolute path of the bundle executable. Resolve only after bundler is installed.
def bundle_bin
  @bundle_bin ||= run("sh -c 'command -v bundle'", phase: "BUNDLER")
end

# True if the user can read the file, including traversing its parent directories.
def readable_by?(user, path)
  system("runuser", "-u", user, "--", "test", "-r", path)
end

# URL for a host, omitting the port when it is the scheme's default.
def server_url(scheme, host, port, default_port)
  port == default_port ? "#{scheme}://#{host}" : "#{scheme}://#{host}:#{port}"
end

# Run a shell command as the service user from the project directory.
def run_in_project(cmd, phase:)
  run_as(SERVICE_USER, "cd #{PROJECT_DIR} && #{cmd}", phase: phase)
end

# Run a production rake task. .env is loaded because booting Rails in
# production requires SECRET_KEY_BASE (db:prepare fails without it).
def run_rake(task, phase:)
  run_in_project(
    "set -a && . #{ENV_FILE} && set +a && RAILS_ENV=production #{bundle_bin} exec rake #{task}",
    phase: phase
  )
end

def ensure_package(*names, phase: "PKG")
  missing = names.flatten.reject { |n| package_installed?(n) }
  if missing.empty?
    skip(phase, "All packages already installed")
  else
    log(phase, "Installing: #{missing.join(', ')}")
    run("apt-get install -y #{missing.join(' ')}", phase: phase)
  end
end

# Add the user to whichever of the groups it is not already in.
def ensure_groups(user, groups, phase: "USER")
  missing = groups - run("id -nG #{user}", phase: phase).split
  if missing.empty?
    skip(phase, "#{user} already in groups #{groups.join(', ')}")
  else
    run("usermod -aG #{missing.join(',')} #{user}", phase: phase)
    ok(phase, "Added #{user} to groups #{missing.join(', ')}")
  end
end

def ensure_service(name, enabled: true, phase: "SVC")
  if enabled
    unless service_enabled?(name)
      run("systemctl enable #{name}", phase: phase)
      ok(phase, "Enabled #{name}")
    else
      skip(phase, "#{name} already enabled")
    end
  else
    if service_enabled?(name)
      run("systemctl disable --now #{name}", phase: phase, abort_on_fail: false)
      ok(phase, "Disabled #{name}")
    else
      skip(phase, "#{name} already disabled")
    end
  end
end

# -- Phase 1: Preflight ------------------------------------------------------

def phase_preflight
  phase = "PREFLIGHT"
  log(phase, "Verifying prerequisites...")

  bail("This script must be run as root.") unless Process.uid.zero?

  if PROJECT_OWNER_UID.zero?
    bail("#{PROJECT_DIR} is owned by root. Clone the repository as the login account " \
         "that holds the GitHub deploy key (without sudo), or chown it to that account, then re-run.")
  end
  ok(phase, "Project #{PROJECT_DIR} owned by #{SERVICE_USER}")

  # Check Debian
  unless File.exist?("/etc/os-release")
    bail("Cannot determine OS: /etc/os-release not found.")
  end
  os_info = File.read("/etc/os-release")
  unless os_info.match?(/^ID=debian$/m)
    bail("This script only supports Debian. Detected: #{os_info[/^ID=(.*)$/m, 1]}")
  end
  ok(phase, "Running on Debian")

  version = os_info[/^VERSION_ID="?(\d+)"?$/m, 1]
  if version != "13"
    log(phase, "WARNING: Expected Debian 13, detected version #{version || 'unknown'}.")
    answer = prompt("Continue anyway? (y/N)")
    bail("Aborted by user.") unless answer&.downcase == "y"
  else
    ok(phase, "Debian version 13 confirmed")
  end

  # Check internet
  log(phase, "Checking internet connectivity...")
  unless system("curl -s --max-time 5 https://deb.debian.org > /dev/null 2>&1")
    bail("No internet connectivity. Cannot reach deb.debian.org.")
  end
  ok(phase, "Internet connectivity confirmed")

  # Load or create settings, dropping keys that are now derived
  settings = load_settings
  OBSOLETE_SETTINGS.each { |key| settings.delete(key) }

  # Puma serves the TLS certificate in server modes and wayvnc uses it in kiosk
  # modes, so every mode needs it.
  configure_tls_settings(settings) if setup_server? || setup_kiosk?

  if setup_kiosk?
    # Detect display output. If none is found, keep "auto": the session's
    # autostart then picks the first output the compositor reports.
    if settings["display_output"].nil? || settings["display_output"] == AUTO_DISPLAY_OUTPUT
      detected = detect_display_outputs
      if detected.length == 1
        settings["display_output"] = detected.first
        log(phase, "Auto-detected display output: #{detected.first}")
      elsif detected.length > 1
        settings["display_output"] = prompt_choice(
          "Multiple display outputs detected. Select one:", detected, phase: phase
        )
      else
        log(phase, "No connected display outputs detected; keeping '#{AUTO_DISPLAY_OUTPUT}'")
        settings["display_output"] = AUTO_DISPLAY_OUTPUT
      end
    end

    # Prompt for rotation
    if settings["rotation"].nil? || (interactive? && settings["rotation"] == DEFAULT_ROTATION)
      settings["rotation"] = prompt_choice(
        "Select display rotation:", ROTATION_VALUES, phase: phase
      )
    end
    unless ROTATION_VALUES.include?(settings["rotation"])
      bail("rotation in #{SETTINGS_FILE} must be one of: #{ROTATION_VALUES.join(', ')}.")
    end

    # Default to the local server's plain HTTP listener, which serves loopback
    # clients without redirecting to HTTPS, so the kiosk never needs the CA.
    # In kiosk-only mode, prompt for the server URL since it may not be localhost.
    local_url = server_url(HTTP_SCHEME, LOCALHOST,
      port_setting(settings, "http_port", Weatherbox::TlsEnv::DEFAULT_HTTP_PORT),
      Weatherbox::TlsEnv::DEFAULT_HTTP_PORT)
    if MODE == :kiosk
      settings["url"] = prompt("WeatherBox server URL", default: settings["url"] || local_url)
    else
      settings["url"] ||= local_url
    end

    configure_vnc_settings(settings, phase)

    # Apply defaults for any missing keys
    settings["reboot_time"]  ||= "03:00"
  end

  save_settings(settings)
  ok(phase, "Configuration saved to #{SETTINGS_FILE}")

  # Fail before installing anything if the TLS files are not in place
  check_tls_files(settings, phase) if setup_server? || setup_kiosk?

  settings
end

# Prompt for the TLS certificate and key paths, and fill in the listener ports.
def configure_tls_settings(settings)
  settings["tls_cert_file"] = prompt("TLS certificate file",
    default: settings["tls_cert_file"] || DEFAULT_TLS_CERT_FILE)
  settings["tls_key_file"] = prompt("TLS private key file",
    default: settings["tls_key_file"] || DEFAULT_TLS_KEY_FILE)
  settings["tls_port"] = port_setting(settings, "tls_port", Weatherbox::TlsEnv::DEFAULT_TLS_PORT)
  settings["http_port"] = port_setting(settings, "http_port", Weatherbox::TlsEnv::DEFAULT_HTTP_PORT)
end

# Fill in the wayvnc listener and credentials. The password is prompted for
# only when missing; a blank answer, or a non-interactive run, generates one.
def configure_vnc_settings(settings, phase)
  settings["vnc_address"] ||= DEFAULT_VNC_ADDRESS
  settings["vnc_port"] = port_setting(settings, "vnc_port", DEFAULT_VNC_PORT)
  settings["vnc_username"] ||= SERVICE_USER
  return unless settings["vnc_password"].to_s.empty?

  password = prompt_secret("VNC password (leave blank to generate one)")
  if password.to_s.empty?
    password = SecureRandom.base64(VNC_PASSWORD_BYTES)
    log(phase, "Generated a VNC password. It is stored as vnc_password in #{SETTINGS_FILE}.")
  end
  settings["vnc_password"] = password
end

def port_setting(settings, key, default)
  Integer(settings.fetch(key, default))
rescue ArgumentError, TypeError
  bail("#{key} in #{SETTINGS_FILE} must be an integer port number.")
end

def check_tls_files(settings, phase)
  # Create the default directory so that it is clear where the files belong
  FileUtils.mkdir_p(TLS_DIR)

  cert, key = settings.values_at("tls_cert_file", "tls_key_file")
  missing = [cert, key].reject { |path| File.file?(path) }
  unless missing.empty?
    bail("TLS file not found: #{missing.join(', ')}\n" \
         "Place the certificate at #{cert} and the private key at #{key} " \
         "(or set tls_cert_file and tls_key_file in #{SETTINGS_FILE}), then re-run. " \
         "Kiosk-only mode needs them too, for wayvnc's TLS encryption.")
  end
  ok(phase, "TLS certificate and key present")
end

def load_settings
  return {} unless File.exist?(SETTINGS_FILE)

  JSON.parse(File.read(SETTINGS_FILE))
rescue JSON::ParserError => e
  log("SETTINGS", "WARNING: Failed to parse #{SETTINGS_FILE}: #{e.message}")
  {}
end

# Written as root into the owner's clone, so hand the file back to the owner.
def save_settings(settings)
  FileUtils.mkdir_p(File.dirname(SETTINGS_FILE))
  File.write(SETTINGS_FILE, JSON.pretty_generate(settings))
  ensure_permissions(SETTINGS_FILE, mode: SETTINGS_FILE_MODE, owner: SERVICE_USER, phase: "SETTINGS")
end

def detect_display_outputs
  outputs = []
  Dir.glob("/sys/class/drm/card*-*/status").each do |status_file|
    next unless File.read(status_file).strip == "connected"

    # Strip the "cardN-" prefix from the sysfs name (e.g., card0-HDMI-A-1) to
    # get the DRM connector name (HDMI-A-1), which Wayland uses as the output name
    dirname = File.basename(File.dirname(status_file))
    outputs << dirname.sub(/^card\d+-/, "")
  end
  outputs.sort
end

# -- Phase 2: System Packages ------------------------------------------------

def phase_packages
  phase = "PACKAGES"
  log(phase, "Installing system packages...")

  run("apt-get update", phase: phase)
  packages = BASE_PACKAGES.dup
  packages += SERVER_PACKAGES if setup_server?
  packages += KIOSK_PACKAGES if setup_kiosk?
  ensure_package(packages, phase: phase)

  # Verify Ruby version
  ruby_version = run("ruby -e 'puts RUBY_VERSION'", phase: phase)
  if Gem::Version.new(ruby_version) < Gem::Version.new(MIN_RUBY_VERSION)
    bail("Ruby #{MIN_RUBY_VERSION}+ required, but #{ruby_version} is installed.")
  end
  ok(phase, "Ruby #{ruby_version} meets minimum requirement (#{MIN_RUBY_VERSION})")

  # Install the bundler version that Gemfile.lock was generated with (server only)
  if setup_server?
    version = locked_bundler_version
    if system("gem list -i bundler -v #{version} > /dev/null 2>&1")
      skip(phase, "Bundler #{version} already installed")
    else
      run("gem install bundler -v #{version} --no-document", phase: phase)
      ok(phase, "Installed bundler #{version}")
    end
    ok(phase, "Using #{bundle_bin}")
  end
end

# -- Phase 3: Application Setup ----------------------------------------------

def phase_application(settings)
  phase = "APP"

  # The display session runs as the clone owner
  ensure_groups(SERVICE_USER, SESSION_GROUPS, phase: phase) if setup_kiosk?

  # Puma and wayvnc both run as the service user. The private key must be
  # readable only by that user.
  key = settings["tls_key_file"]
  ensure_permissions(key, mode: TLS_KEY_MODE, owner: SERVICE_USER, phase: phase)
  ensure_permissions(settings["tls_cert_file"], mode: TLS_CERT_MODE, owner: SERVICE_USER, phase: phase)
  unless readable_by?(SERVICE_USER, key)
    log(phase, "WARNING: #{SERVICE_USER} cannot read #{key}. Check the permissions of its parent directories.")
  end

  return unless setup_server?

  # Bundle install into vendor/bundle, skipping development and test gems.
  # Both settings are recorded in .bundle/config.
  log(phase, "Running bundle install...")
  run_in_project(
    "#{bundle_bin} config set --local deployment true && " \
    "#{bundle_bin} config set --local without \"#{BUNDLE_WITHOUT_GROUPS}\" && " \
    "#{bundle_bin} install",
    phase: phase
  )
  ok(phase, "Bundle install complete")

  # Generate SECRET_KEY_BASE if not present
  if File.exist?(ENV_FILE) && File.read(ENV_FILE).include?("SECRET_KEY_BASE=")
    skip(phase, "SECRET_KEY_BASE already set in #{ENV_FILE}")
  else
    secret = run("openssl rand -hex 64", phase: phase)
    env_content = File.exist?(ENV_FILE) ? File.read(ENV_FILE) : ""
    env_content += "SECRET_KEY_BASE=#{secret}\n"
    File.write(ENV_FILE, env_content, perm: ENV_FILE_MODE)
    ok(phase, "Generated SECRET_KEY_BASE")
  end
  ensure_permissions(ENV_FILE, mode: ENV_FILE_MODE, owner: SERVICE_USER, phase: phase)

  # Database setup
  log(phase, "Preparing database...")
  run_rake("db:prepare", phase: phase)
  ok(phase, "Database prepared")

  # Asset precompilation
  log(phase, "Precompiling assets...")
  run_rake("assets:precompile", phase: phase)
  ok(phase, "Assets precompiled")
end

# -- Phase 4: Logging Minimization -------------------------------------------

def phase_logging
  phase = "LOGGING"
  log(phase, "Configuring logging to reduce SSD wear...")

  # journald: volatile storage in tmpfs
  journald_conf = <<~CONF
    [Journal]
    Storage=volatile
    RuntimeMaxUse=32M
  CONF
  if ensure_file("/etc/systemd/journald.conf.d/weatherbox.conf", journald_conf, phase: phase)
    run("systemctl restart systemd-journald", phase: phase)
  end

  # rsyslog: only write auth logs to disk
  if package_installed?("rsyslog")
    rsyslog_conf = <<~CONF
      # WeatherBox: minimize disk writes. Only security-relevant logs persist.
      # Disable default rules by placing this file early in processing.
      auth,authpriv.*    /var/log/auth.log
      & stop
    CONF
    if ensure_file("/etc/rsyslog.d/00-weatherbox.conf", rsyslog_conf, phase: phase)
      run("systemctl restart rsyslog", phase: phase, abort_on_fail: false)
    end
  else
    skip(phase, "rsyslog not installed, skipping rsyslog configuration")
  end
end

# -- Phase 5: Display (labwc on Wayland) -------------------------------------

def phase_display(settings)
  phase = "DISPLAY"
  log(phase, "Configuring labwc display sessions...")

  # Disable existing display managers
  DISPLAY_MANAGERS.each do |dm|
    if service_active?(dm) || service_enabled?(dm)
      ensure_service(dm, enabled: false, phase: phase)
    end
  end

  # One labwc config directory per display mode. Only the desktop has a menu.
  DISPLAY_MODES.each do |mode|
    dir = File.join(LABWC_CONFIG_DIR, mode)
    locals = labwc_template_locals(settings, mode)
    files = { LABWC_RC_FILE => CONFIG_FILE_MODE, LABWC_AUTOSTART_FILE => EXECUTABLE_MODE }
    files[LABWC_MENU_FILE] = CONFIG_FILE_MODE if mode == DESKTOP_DISPLAY_MODE
    files[LABWC_SESSION_FILE] = EXECUTABLE_MODE if mode == KIOSK_DISPLAY_MODE
    files.each do |name, mode_bits|
      ensure_file(File.join(dir, name), render_labwc_template(name, locals), mode: mode_bits, phase: phase)
    end
  end

  write_wayvnc_config(settings, phase)

  # Firefox ESR policy: suppress first-run wizard, update checks, session restore
  firefox_policy = JSON.pretty_generate({
    "policies" => {
      "DisableAppUpdate" => true,
      "DontCheckDefaultBrowser" => true,
      "OverrideFirstRunPage" => "",
      "OverridePostUpdatePage" => "",
      "DisableProfileRefresh" => true,
      "DisableTelemetry" => true,
      "Preferences" => {
        "browser.sessionstore.resume_from_crash" => { "Value" => false, "Status" => "locked" },
        "browser.shell.checkDefaultBrowser" => { "Value" => false, "Status" => "locked" },
        "datareporting.policy.dataSubmissionEnabled" => { "Value" => false, "Status" => "locked" }
      }
    }
  })
  ensure_file("/etc/firefox-esr/policies/policies.json", firefox_policy, phase: phase)
end

# Write the session user's wayvnc config, which autostart passes to wayvnc.
def write_wayvnc_config(settings, phase)
  path = File.join(Etc.getpwnam(SERVICE_USER).dir, WAYVNC_CONFIG_RELATIVE)
  # Create missing parent directories as the user so that it owns them
  run_as(SERVICE_USER, "mkdir -p #{File.dirname(path)}", phase: phase)

  broken_crypto = if wayvnc_supports_broken_crypto?(phase)
                    "allow_broken_crypto=true"
                  else
                    "# allow_broken_crypto needs wayvnc #{WAYVNC_BROKEN_CRYPTO_MIN_VERSION} or later; " \
                      "re-run the installer after upgrading."
                  end
  config = <<~CONF
    # WeatherBox wayvnc config. Rendered by script/initial_setup.rb from
    # setup.json. Edits are overwritten.
    # TLS (VeNCrypt) encrypts connections from modern clients. relax_encryption
    # and allow_broken_crypto admit legacy VNC password clients such as RealVNC
    # Viewer and xrdp's VNC backend, which is the hook for RDP later.
    address=#{settings['vnc_address']}
    port=#{settings['vnc_port']}
    enable_auth=true
    relax_encryption=true
    #{broken_crypto}
    username=#{settings['vnc_username']}
    password=#{settings['vnc_password']}
    private_key_file=#{settings['tls_key_file']}
    certificate_file=#{settings['tls_cert_file']}
  CONF
  ensure_file(path, config, phase: phase)
  ensure_permissions(path, mode: WAYVNC_CONFIG_MODE, owner: SERVICE_USER, phase: phase)
end

# True if the installed wayvnc accepts the allow_broken_crypto key.
def wayvnc_supports_broken_crypto?(phase)
  # Debian version, e.g. "0.9.1-1" or "1:0.10.0-1": drop the epoch and revision
  version = run("dpkg-query -W -f='${Version}' wayvnc", phase: phase).sub(/\A\d+:/, "")[/\A[\d.]+/]
  version && Gem::Version.new(version) >= Gem::Version.new(WAYVNC_BROKEN_CRYPTO_MIN_VERSION)
end

# Values that the labwc templates in etc/labwc/ use. A nil output means
# "auto"; a nil transform means no rotation.
def labwc_template_locals(settings, mode)
  output = settings["display_output"]
  rotation = settings["rotation"]
  url = settings["url"]
  {
    mode: mode,
    kiosk: mode == KIOSK_DISPLAY_MODE,
    output: output == AUTO_DISPLAY_OUTPUT ? nil : output,
    transform: rotation == DEFAULT_ROTATION ? nil : ROTATION_TRANSFORMS.fetch(rotation),
    touch_matrix: settings[TOUCH_CALIBRATION_SETTING],
    url: url,
    health_url: "#{url.chomp('/')}#{HEALTH_CHECK_PATH}",
    server_wait_seconds: SERVER_WAIT_SECONDS,
    restart_delay: RESTART_DELAY_SECONDS,
    wayvnc_config: WAYVNC_CONFIG_RELATIVE
  }
end

# Render etc/labwc/<name>.erb. Templates escape values themselves, with
# ERB::Util.h for XML and Shellwords.escape for shell.
def render_labwc_template(name, locals)
  template = File.read(File.join(LABWC_TEMPLATE_DIR, name + TEMPLATE_EXTENSION))
  ERB.new(template, trim_mode: "-").result_with_hash(locals)
end

# -- Phase 6: systemd Services -----------------------------------------------

def phase_services(settings)
  phase = "SERVICES"
  log(phase, "Configuring systemd services...")

  if setup_server?
    # WeatherBox web application service. Puma terminates TLS itself, and the
    # ambient capability lets the unprivileged service user bind ports below 1024.
    tls = Weatherbox::TlsEnv
    weatherbox_service = <<~UNIT
      [Unit]
      Description=WeatherBox Web Application
      After=network-online.target
      Wants=network-online.target

      [Service]
      Type=simple
      User=#{SERVICE_USER}
      WorkingDirectory=#{PROJECT_DIR}
      EnvironmentFile=#{ENV_FILE}
      Environment=RAILS_ENV=production
      Environment=RAILS_LOG_LEVEL=warn
      Environment=#{tls::CERT_PATH_VAR}=#{settings['tls_cert_file']}
      Environment=#{tls::KEY_PATH_VAR}=#{settings['tls_key_file']}
      Environment=#{tls::TLS_PORT_VAR}=#{settings['tls_port']}
      Environment=#{tls::HTTP_PORT_VAR}=#{settings['http_port']}
      AmbientCapabilities=CAP_NET_BIND_SERVICE
      ExecStart=#{bundle_bin} exec puma -C config/puma.rb
      Restart=always
      RestartSec=5

      [Install]
      WantedBy=multi-user.target
    UNIT
    ensure_file("/etc/systemd/system/weatherbox.service", weatherbox_service, phase: phase)
  end

  if setup_kiosk?
    # When the server runs locally, the display sessions depend on it
    server_deps = if setup_server?
                    "After=weatherbox.service\nWants=weatherbox.service\n"
                  else
                    ""
                  end
    DISPLAY_MODES.each do |mode|
      ensure_file("/etc/systemd/system/#{display_unit(mode)}", display_service(mode, server_deps), phase: phase)
    end
  end

  run("systemctl daemon-reload", phase: phase)

  ensure_service("weatherbox.service", enabled: true, phase: phase) if setup_server?
  configure_firewall(settings, phase)

  if setup_kiosk?
    disable_stock_wayvnc(phase)
    ensure_service(display_unit(KIOSK_DISPLAY_MODE), enabled: true, phase: phase)
    run("systemctl set-default graphical.target", phase: phase, abort_on_fail: false)
    ok(phase, "Default target set to graphical.target")
  end
end

# Stop and disable the distribution's wayvnc services where they exist, so that
# the per-session wayvnc can bind its port.
def disable_stock_wayvnc(phase)
  STOCK_WAYVNC_UNITS.each do |unit|
    next unless system("systemctl cat #{unit} > /dev/null 2>&1")

    if service_enabled?(unit) || service_active?(unit)
      run("systemctl disable --now #{unit}", phase: phase, abort_on_fail: false)
      ok(phase, "Disabled stock #{unit}")
    else
      skip(phase, "Stock #{unit} already disabled")
    end
  end
end

# labwc -S argument for the kiosk: the rendered session script.
def session_option(mode)
  return "" unless mode == KIOSK_DISPLAY_MODE

  " -S #{File.join(LABWC_CONFIG_DIR, mode, LABWC_SESSION_FILE)}"
end

def display_unit(mode)
  "weatherbox-#{mode}.service"
end

# systemd unit that runs labwc for a display mode on tty7 as the clone owner.
# PAMName=login makes logind register a seat session and export
# XDG_RUNTIME_DIR, which labwc needs for DRM access without a display manager.
# logind only activates a session whose VT is in the foreground, so chvt
# switches to tty7 first (the + runs it as root).
#
# PAMName=login moves labwc into a logind session scope, outside the unit's
# cgroup, so systemd cannot kill the session's children on stop. The session
# therefore supervises itself: in kiosk mode Firefox is labwc's primary client
# (-S), so labwc exits when Firefox exits and systemd restarts the whole unit;
# the autostart loops check LABWC_PID and end when their compositor is gone.
# StartLimitIntervalSec=0 keeps systemd restarting a kiosk that crashes often.
def display_service(mode, server_deps)
  other = (DISPLAY_MODES - [mode]).first
  <<~UNIT
    [Unit]
    Description=WeatherBox #{mode.capitalize} Session (labwc)
    After=systemd-user-sessions.service
    StartLimitIntervalSec=0
    #{server_deps}Conflicts=#{display_unit(other)}

    [Service]
    Type=simple
    User=#{SERVICE_USER}
    PAMName=login
    TTYPath=/dev/#{DISPLAY_TTY}
    TTYReset=yes
    TTYVHangup=yes
    TTYVTDisallocate=yes
    StandardInput=tty
    StandardOutput=journal
    StandardError=journal
    UtmpIdentifier=#{DISPLAY_TTY}
    UtmpMode=user
    ExecStartPre=+/usr/bin/chvt #{DISPLAY_VT}
    ExecStart=/usr/bin/labwc -C #{File.join(LABWC_CONFIG_DIR, mode)}#{session_option(mode)}
    Restart=#{DISPLAY_RESTART_POLICY.fetch(mode)}
    RestartSec=#{RESTART_DELAY_SECONDS}

    [Install]
    WantedBy=graphical.target
  UNIT
end

# Open the server's HTTP and HTTPS ports, and the kiosk's VNC port, when ufw
# is installed and active.
def configure_firewall(settings, phase)
  unless system("command -v ufw > /dev/null 2>&1") && run("ufw status", phase: phase).match?(UFW_ACTIVE_PATTERN)
    skip(phase, "ufw not installed or not active")
    return
  end

  ports = []
  ports += settings.values_at("http_port", "tls_port") if setup_server?
  ports << settings["vnc_port"] if setup_kiosk?
  ports.each do |port|
    run("ufw allow #{port}/tcp", phase: phase)
  end
  ok(phase, "Firewall allows ports #{ports.join(', ')}")
end

# -- Phase 7: Unattended Upgrades --------------------------------------------

def phase_upgrades(settings)
  phase = "UPGRADES"
  log(phase, "Configuring unattended security upgrades...")

  run("dpkg-reconfigure -f noninteractive unattended-upgrades", phase: phase, abort_on_fail: false)

  reboot_time = settings["reboot_time"] || "03:00"

  upgrade_conf = <<~CONF
    Unattended-Upgrade::Origins-Pattern { "origin=Debian,codename=trixie,label=Debian-Security"; };
    Unattended-Upgrade::Automatic-Reboot "true";
    Unattended-Upgrade::Automatic-Reboot-Time "#{reboot_time}";
  CONF
  ensure_file("/etc/apt/apt.conf.d/50weatherbox-unattended", upgrade_conf, phase: phase)
end

# -- Phase 8: Verification ---------------------------------------------------

def phase_verify(settings)
  phase = "VERIFY"
  log(phase, "Starting verification...")

  if setup_server?
    # (Re)start the web application so that pulled code and new settings take effect
    run("systemctl restart weatherbox.service", phase: phase)

    # Poll health check. -k skips certificate verification: the certificate is
    # signed by the user's private CA, which may not be in the system trust store.
    log(phase, "Waiting for WeatherBox to become healthy...")
    health_url = "#{server_url(HTTPS_SCHEME, LOCALHOST, settings['tls_port'], Weatherbox::TlsEnv::DEFAULT_TLS_PORT)}#{HEALTH_CHECK_PATH}"
    healthy = false
    30.times do
      if system("curl -sfk #{health_url} > /dev/null 2>&1")
        healthy = true
        break
      end
      sleep 1
    end

    if healthy
      ok(phase, "WeatherBox is healthy")
    else
      log(phase, "WARNING: Health check did not pass within 30 seconds")
    end
  end

  # Print summary
  mode_labels = { full: "Full", server: "Server", kiosk: "Kiosk" }
  puts
  puts "=" * 60
  puts "  WeatherBox #{mode_labels[MODE]} Setup Complete"
  puts "=" * 60
  puts
  puts "  Install path:      #{PROJECT_DIR}"

  if setup_server?
    puts "  HTTPS URL:         #{server_url(HTTPS_SCHEME, Etc.uname[:nodename], settings['tls_port'], Weatherbox::TlsEnv::DEFAULT_TLS_PORT)}"
    puts "  Service user:      #{SERVICE_USER}"
  end

  if setup_kiosk?
    puts "  Display user:      #{SERVICE_USER}"
    puts "  Kiosk URL:         #{settings['url']}"
    puts "  VNC:               #{settings['vnc_address']}:#{settings['vnc_port']} (user #{settings['vnc_username']})"
  end

  services = []
  services << "weatherbox" if setup_server?
  services << display_unit(KIOSK_DISPLAY_MODE) if setup_kiosk?
  puts "  Services enabled:  #{services.join(', ')}"
  puts "  Reboot schedule:   #{settings['reboot_time'] || '03:00'}"
  puts

  if setup_server?
    puts "  Manage the server:"
    puts "    sudo systemctl start|stop weatherbox"
    puts "    journalctl -u weatherbox -f"
    puts
  end

  if setup_kiosk?
    puts "  Manage the kiosk:"
    puts "    sudo systemctl start|stop #{display_unit(KIOSK_DISPLAY_MODE)}"
    puts "    sudo #{SCRIPT_DIR}/kiosk-switch.sh #{DISPLAY_MODES.join('|')}|status"
    puts
  end

  puts "=" * 60

  # Offer to start kiosk now
  if setup_kiosk? && interactive?
    answer = prompt("Start kiosk display now? (Y/n)")
    if answer.nil? || answer.empty? || answer.downcase == "y"
      run("systemctl start #{display_unit(KIOSK_DISPLAY_MODE)}", phase: phase)
      ok(phase, "Kiosk display started")
    end
  end
end

# -- Main ---------------------------------------------------------------------

def main
  mode_labels = { full: "Full", server: "Server-Only", kiosk: "Kiosk-Only" }
  puts "WeatherBox #{mode_labels[MODE]} Setup"
  puts "-" * 40

  settings = phase_preflight
  phase_packages
  phase_application(settings)
  phase_logging
  phase_display(settings) if setup_kiosk?
  phase_services(settings)
  phase_upgrades(settings)
  phase_verify(settings)
end

main
