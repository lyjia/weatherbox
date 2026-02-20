module Weatherbox
  # Manages application settings stored in settings.json at the project root.
  # Creates the file with defaults if it does not exist.
  class Settings
    SETTINGS_PATH = Rails.root.join("settings.json").freeze

    DEFAULTS = {
      global: {
        location: {
          name: "Seattle, WA",
          latitude: 47.6062,
          longitude: -122.3321
        }
      },
      weather: {
        additional_locations: [
          { name: "New York, NY", latitude: 40.7128, longitude: -74.0060 },
          { name: "Los Angeles, CA", latitude: 34.0522, longitude: -118.2437 }
        ],
        update_interval_minutes: 30,
        temperature_unit: "fahrenheit"
      },
      map: {
        google_maps_api_key: nil,
        zoom: 10
      },
      calendar: {
        world_clocks: [
          { label: "NYC", timezone: "America/New_York" },
          { label: "London", timezone: "Europe/London" },
          { label: "Tokyo", timezone: "Asia/Tokyo" }
        ],
        google_calendar_id: nil,
        google_calendar_api_key: nil,
        google_service_account_file: nil,
        update_interval_minutes: 5
      },
      kiosk: {
        display_output: "auto",
        rotation: "normal",
        url: Weatherbox::Constants::KIOSK_DEFAULT_URL,
        install_path: Weatherbox::Constants::KIOSK_INSTALL_PATH,
        kiosk_user: Weatherbox::Constants::KIOSK_DISPLAY_USER,
        app_user: Weatherbox::Constants::KIOSK_APP_USER,
        reboot_time: Weatherbox::Constants::KIOSK_DEFAULT_REBOOT_TIME
      }
    }.freeze

    class << self
      def load
        Rails.cache.fetch("weatherbox:settings", expires_in: Weatherbox::Constants::RESPONSE_CACHE_TTL) do
          create_default! unless File.exist?(SETTINGS_PATH)
          data = JSON.parse(File.read(SETTINGS_PATH), symbolize_names: true)
          DEFAULTS.deep_merge(data)
        end
      end

      def save(settings)
        File.write(SETTINGS_PATH, JSON.pretty_generate(settings))
      end

      def update(updates)
        current = load
        merged = current.deep_merge(updates)
        save(merged)
        Rails.cache.delete("weatherbox:settings")
        merged
      end

      private

      def create_default!
        save(DEFAULTS)
      end
    end
  end
end
