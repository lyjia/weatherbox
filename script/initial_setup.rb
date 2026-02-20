#!/usr/bin/env ruby
# frozen_string_literal: true

# WeatherBox Initial Setup Script
#
# Converts a fresh Debian 13 install (with SSH configured) into a fully
# operational WeatherBox kiosk. Idempotent: safe to re-run at any time.
#
# Usage: sudo ruby script/initial_setup.rb [--server-only | --kiosk-only]
#    or: sudo script/initial_setup.sh [--server-only | --kiosk-only]
#
# Modes:
#   (default)       Full setup: Rails app + X11 + Firefox kiosk display
#   --server-only   Rails server only: no X11, no display, no kiosk user
#   --kiosk-only    Kiosk display only: no Rails app. Prompts for server URL.

require "json"
require "fileutils"
require "open3"
require "digest"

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

INSTALL_PATH       = "/opt/weatherbox"
SETTINGS_FILE      = File.join(INSTALL_PATH, "settings.json")
ENV_FILE           = File.join(INSTALL_PATH, ".env")
SCRIPT_DIR         = File.expand_path(File.dirname(__FILE__))
PROJECT_DIR        = File.expand_path("..", SCRIPT_DIR)
ROTATION_VALUES    = %w[normal left right inverted].freeze
MIN_RUBY_VERSION   = "3.3"

APP_USER           = "weatherbox"
KIOSK_USER         = "weatherbox-kiosk"

BASE_PACKAGES      = %w[
  jq curl ruby
  unattended-upgrades apt-listchanges
].freeze

SERVER_PACKAGES    = %w[
  build-essential libsqlite3-dev libffi-dev libyaml-dev
  ruby-dev
].freeze

KIOSK_PACKAGES     = %w[
  xserver-xorg xinit x11-xserver-utils
  firefox-esr
  mate-desktop-environment-core
  unclutter
].freeze

DISPLAY_MANAGERS   = %w[gdm gdm3 lightdm sddm].freeze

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

def user_exists?(name)
  system("id #{name} > /dev/null 2>&1")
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

def ensure_package(*names, phase: "PKG")
  missing = names.flatten.reject { |n| package_installed?(n) }
  if missing.empty?
    skip(phase, "All packages already installed")
  else
    log(phase, "Installing: #{missing.join(', ')}")
    run("apt-get install -y #{missing.join(' ')}", phase: phase)
  end
end

def ensure_user(name, home:, shell:, system_user: true, groups: [], phase: "USER")
  if user_exists?(name)
    skip(phase, "User #{name} already exists")
  else
    flags = system_user ? "-r" : ""
    run("useradd #{flags} -m -d #{home} -s #{shell} #{name}", phase: phase)
    ok(phase, "Created user #{name}")
  end
  groups.each do |g|
    run("usermod -aG #{g} #{name}", phase: phase, abort_on_fail: false)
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

  # Load or create settings
  settings = load_settings

  if setup_kiosk?
    kiosk = settings["kiosk"] || {}

    # Detect display output
    if kiosk["display_output"].nil? || kiosk["display_output"] == "auto"
      detected = detect_display_outputs
      if detected.length == 1
        kiosk["display_output"] = detected.first
        log(phase, "Auto-detected display output: #{detected.first}")
      elsif detected.length > 1
        kiosk["display_output"] = prompt_choice(
          "Multiple display outputs detected. Select one:", detected, phase: phase
        )
      else
        log(phase, "No connected display outputs detected; keeping 'auto'")
        kiosk["display_output"] = "auto"
      end
    end

    # Prompt for rotation
    if kiosk["rotation"].nil? || (interactive? && kiosk["rotation"] == "normal")
      kiosk["rotation"] = prompt_choice(
        "Select display rotation:", ROTATION_VALUES, phase: phase
      )
    end

    # In kiosk-only mode, prompt for the server URL since it may not be localhost
    if MODE == :kiosk
      default_url = kiosk["url"] || "http://localhost:3000"
      kiosk["url"] = prompt("WeatherBox server URL", default: default_url)
    else
      kiosk["url"] ||= "http://localhost:3000"
    end

    # Apply defaults for any missing keys
    kiosk["install_path"] ||= INSTALL_PATH
    kiosk["kiosk_user"]   ||= KIOSK_USER
    kiosk["app_user"]     ||= APP_USER
    kiosk["reboot_time"]  ||= "03:00"

    settings["kiosk"] = kiosk
    save_settings(settings)
    ok(phase, "Kiosk configuration saved to #{SETTINGS_FILE}")
  end

  settings
end

def load_settings
  return {} unless File.exist?(SETTINGS_FILE)

  JSON.parse(File.read(SETTINGS_FILE))
rescue JSON::ParserError => e
  log("SETTINGS", "WARNING: Failed to parse #{SETTINGS_FILE}: #{e.message}")
  {}
end

def save_settings(settings)
  FileUtils.mkdir_p(File.dirname(SETTINGS_FILE))
  File.write(SETTINGS_FILE, JSON.pretty_generate(settings))
end

def detect_display_outputs
  outputs = []
  Dir.glob("/sys/class/drm/card*-*/status").each do |status_file|
    next unless File.read(status_file).strip == "connected"

    # Translate sysfs name (e.g., card0-HDMI-A-1) to xrandr name (HDMI-A-1)
    dirname = File.basename(File.dirname(status_file))
    # Strip "cardN-" prefix
    xrandr_name = dirname.sub(/^card\d+-/, "")
    outputs << xrandr_name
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

  # Install bundler if needed (required for server setup)
  if setup_server?
    unless system("gem list -i bundler > /dev/null 2>&1")
      run("gem install bundler", phase: phase)
      ok(phase, "Installed bundler")
    else
      skip(phase, "Bundler already installed")
    end
  end
end

# -- Phase 3: Application Setup ----------------------------------------------

def phase_application(settings)
  phase = "APP"

  if setup_server?
    # Create application user
    ensure_user(APP_USER,
      home: INSTALL_PATH,
      shell: "/bin/bash",
      phase: phase
    )
  end

  if setup_kiosk?
    # Create kiosk display user
    ensure_user(KIOSK_USER,
      home: "/home/#{KIOSK_USER}",
      shell: "/usr/sbin/nologin",
      groups: %w[video input],
      phase: phase
    )
  end

  if setup_server?
    # Copy application files if not already at install path
    if PROJECT_DIR != INSTALL_PATH
      if Dir.exist?(INSTALL_PATH) && File.exist?(File.join(INSTALL_PATH, "Gemfile"))
        skip(phase, "Application already present at #{INSTALL_PATH}")
      else
        log(phase, "Copying application to #{INSTALL_PATH}...")
        FileUtils.mkdir_p(INSTALL_PATH)
        run("rsync -a --exclude='.git' --exclude='tmp' --exclude='log' #{PROJECT_DIR}/ #{INSTALL_PATH}/", phase: phase)
        ok(phase, "Application copied to #{INSTALL_PATH}")
      end
      run("chown -R #{APP_USER}:#{APP_USER} #{INSTALL_PATH}", phase: phase)
    end

    # Bundle install
    log(phase, "Running bundle install...")
    run_as(APP_USER, "cd #{INSTALL_PATH} && bundle install --deployment", phase: phase)
    ok(phase, "Bundle install complete")

    # Generate SECRET_KEY_BASE if not present
    if File.exist?(ENV_FILE) && File.read(ENV_FILE).include?("SECRET_KEY_BASE=")
      skip(phase, "SECRET_KEY_BASE already set in #{ENV_FILE}")
    else
      secret = run("openssl rand -hex 64", phase: phase)
      env_content = File.exist?(ENV_FILE) ? File.read(ENV_FILE) : ""
      env_content += "SECRET_KEY_BASE=#{secret}\n"
      File.write(ENV_FILE, env_content)
      FileUtils.chown(APP_USER, APP_USER, ENV_FILE)
      FileUtils.chmod(0o600, ENV_FILE)
      ok(phase, "Generated SECRET_KEY_BASE")
    end

    # Database setup
    log(phase, "Preparing database...")
    run_as(APP_USER, "cd #{INSTALL_PATH} && RAILS_ENV=production bin/rails db:prepare", phase: phase)
    ok(phase, "Database prepared")

    # Asset precompilation
    log(phase, "Precompiling assets...")
    run_as(APP_USER, "cd #{INSTALL_PATH} && RAILS_ENV=production bin/rails assets:precompile", phase: phase)
    ok(phase, "Assets precompiled")
  else
    # Kiosk-only: ensure install directory exists for scripts and settings
    FileUtils.mkdir_p(File.join(INSTALL_PATH, "script"))
  end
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

# -- Phase 5: Display & X Configuration --------------------------------------

def phase_display
  phase = "DISPLAY"
  log(phase, "Configuring X11 display environment...")

  # Disable existing display managers
  DISPLAY_MANAGERS.each do |dm|
    if service_active?(dm) || service_enabled?(dm)
      ensure_service(dm, enabled: false, phase: phase)
    end
  end

  # Allow non-root users to start X via xinit
  xwrapper_conf = <<~CONF
    allowed_users=anybody
    needs_root_rights=yes
  CONF
  ensure_file("/etc/X11/Xwrapper.config", xwrapper_conf, phase: phase)

  # Install session scripts to install path
  %w[kiosk-session.sh mate-session.sh kiosk-switch.sh].each do |script|
    src = File.join(PROJECT_DIR, "script", script)
    dst = File.join(INSTALL_PATH, "script", script)
    if File.exist?(src)
      FileUtils.mkdir_p(File.dirname(dst))
      FileUtils.cp(src, dst)
      FileUtils.chmod(0o755, dst)
      ok(phase, "Installed #{dst}")
    else
      log(phase, "WARNING: Source script #{src} not found, skipping")
    end
  end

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

# -- Phase 6: systemd Services -----------------------------------------------

def phase_services
  phase = "SERVICES"
  log(phase, "Configuring systemd services...")

  if setup_server?
    # WeatherBox web application service
    weatherbox_service = <<~UNIT
      [Unit]
      Description=WeatherBox Web Application
      After=network.target

      [Service]
      Type=simple
      User=#{APP_USER}
      WorkingDirectory=#{INSTALL_PATH}
      EnvironmentFile=#{ENV_FILE}
      Environment=RAILS_ENV=production
      Environment=RAILS_LOG_LEVEL=warn
      ExecStart=/usr/bin/bundle exec puma -C config/puma.rb
      Restart=always
      RestartSec=5

      [Install]
      WantedBy=multi-user.target
    UNIT
    ensure_file("/etc/systemd/system/weatherbox.service", weatherbox_service, phase: phase)
  end

  if setup_kiosk?
    # When the server runs locally, the kiosk services depend on it
    server_deps = if setup_server?
                    "After=weatherbox.service\nWants=weatherbox.service\n"
                  else
                    ""
                  end

    # Kiosk display service (X + Firefox)
    kiosk_service = <<~UNIT
      [Unit]
      Description=WeatherBox Kiosk Display
      #{server_deps}Conflicts=weatherbox-mate.service

      [Service]
      Type=simple
      User=#{KIOSK_USER}
      Environment=HOME=/home/#{KIOSK_USER}
      PAMName=login
      TTYPath=/dev/tty7
      StandardInput=tty
      StandardOutput=journal
      StandardError=journal
      ExecStart=/usr/bin/xinit #{INSTALL_PATH}/script/kiosk-session.sh -- :0 vt7 -keeptty -noreset
      Restart=always
      RestartSec=3

      [Install]
      WantedBy=graphical.target
    UNIT
    ensure_file("/etc/systemd/system/weatherbox-kiosk.service", kiosk_service, phase: phase)

    # MATE desktop service
    mate_service = <<~UNIT
      [Unit]
      Description=WeatherBox MATE Desktop
      #{server_deps}Conflicts=weatherbox-kiosk.service

      [Service]
      Type=simple
      User=#{KIOSK_USER}
      Environment=HOME=/home/#{KIOSK_USER}
      PAMName=login
      TTYPath=/dev/tty7
      StandardInput=tty
      StandardOutput=journal
      StandardError=journal
      ExecStart=/usr/bin/xinit #{INSTALL_PATH}/script/mate-session.sh -- :0 vt7 -keeptty -noreset
      Restart=on-failure
      RestartSec=3

      [Install]
      WantedBy=graphical.target
    UNIT
    ensure_file("/etc/systemd/system/weatherbox-mate.service", mate_service, phase: phase)
  end

  run("systemctl daemon-reload", phase: phase)

  if setup_server?
    ensure_service("weatherbox.service", enabled: true, phase: phase)
  end

  if setup_kiosk?
    ensure_service("weatherbox-kiosk.service", enabled: true, phase: phase)
    run("systemctl set-default graphical.target", phase: phase, abort_on_fail: false)
    ok(phase, "Default target set to graphical.target")
  end
end

# -- Phase 7: Unattended Upgrades --------------------------------------------

def phase_upgrades(settings)
  phase = "UPGRADES"
  log(phase, "Configuring unattended security upgrades...")

  run("dpkg-reconfigure -f noninteractive unattended-upgrades", phase: phase, abort_on_fail: false)

  reboot_time = settings.dig("kiosk", "reboot_time") || "03:00"

  upgrade_conf = <<~CONF
    Unattended-Upgrade::Origins-Pattern { "origin=Debian,codename=trixie,label=Debian-Security"; };
    Unattended-Upgrade::Automatic-Reboot "true";
    Unattended-Upgrade::Automatic-Reboot-Time "#{reboot_time}";
  CONF
  ensure_file("/etc/apt/apt.conf.d/50weatherbox-unattended", upgrade_conf, phase: phase)
end

# -- Phase 8: Verification ---------------------------------------------------

def phase_verify
  phase = "VERIFY"
  log(phase, "Starting verification...")

  if setup_server?
    # Start the web application
    unless service_active?("weatherbox.service")
      run("systemctl start weatherbox.service", phase: phase)
    end

    # Poll health check
    log(phase, "Waiting for WeatherBox to become healthy...")
    healthy = false
    30.times do
      if system("curl -sf http://localhost:3000/up > /dev/null 2>&1")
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
  puts "  Install path:      #{INSTALL_PATH}"

  if setup_server?
    puts "  App user:          #{APP_USER}"
  end

  if setup_kiosk?
    puts "  Kiosk user:        #{KIOSK_USER}"
    puts "  Kiosk URL:         #{load_settings.dig('kiosk', 'url') || 'http://localhost:3000'}"
  end

  services = []
  services << "weatherbox" if setup_server?
  services << "weatherbox-kiosk" if setup_kiosk?
  puts "  Services enabled:  #{services.join(', ')}"
  puts "  Reboot schedule:   #{load_settings.dig('kiosk', 'reboot_time') || '03:00'}"
  puts

  if setup_server?
    puts "  Manage the server:"
    puts "    sudo systemctl start|stop weatherbox"
    puts "    journalctl -u weatherbox -f"
    puts
  end

  if setup_kiosk?
    puts "  Manage the kiosk:"
    puts "    sudo systemctl start|stop weatherbox-kiosk"
    puts "    sudo #{INSTALL_PATH}/script/kiosk-switch.sh kiosk|mate|status"
    puts
  end

  puts "=" * 60

  # Offer to start kiosk now
  if setup_kiosk? && interactive?
    answer = prompt("Start kiosk display now? (Y/n)")
    if answer.nil? || answer.empty? || answer.downcase == "y"
      run("systemctl start weatherbox-kiosk.service", phase: phase)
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
  phase_display if setup_kiosk?
  phase_services
  phase_upgrades(settings)
  phase_verify
end

main
