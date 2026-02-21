module Weatherbox
  # Shared constants used across the application.
  module Constants
    # Short-lived TTL for in-memory response caching (Settings, WeatherService, CalendarService).
    # Keeps cached data fresh while eliminating redundant work on rapid successive requests.
    RESPONSE_CACHE_TTL = 1.minute
  end
end
