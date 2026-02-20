module Weatherbox
  # Shared constants used across the application.
  module Constants
    # Short-lived TTL for in-memory response caching (Settings, WeatherService, CalendarService).
    # Keeps cached data fresh while eliminating redundant work on rapid successive requests.
    RESPONSE_CACHE_TTL = 1.minute

    # Kiosk deployment constants
    KIOSK_INSTALL_PATH = "/opt/weatherbox".freeze
    KIOSK_APP_USER = "weatherbox".freeze
    KIOSK_DISPLAY_USER = "weatherbox-kiosk".freeze
    KIOSK_DEFAULT_URL = "http://localhost:3000".freeze
    KIOSK_DEFAULT_REBOOT_TIME = "03:00".freeze
    KIOSK_ROTATION_VALUES = %w[normal left right inverted].freeze
  end
end
