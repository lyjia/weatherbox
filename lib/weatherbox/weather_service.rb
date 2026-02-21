require "net/http"
require "json"

module Weatherbox
  # Fetches weather data from the Open-Meteo API (free, no key required).
  class WeatherService
    OPEN_METEO_BASE = "https://api.open-meteo.com/v1/forecast"

    HOURLY_PARAMS = %w[
      temperature_2m
      relative_humidity_2m
      precipitation_probability
      weather_code
      wind_speed_10m
    ].freeze

    DAILY_PARAMS = %w[
      weather_code
      temperature_2m_max
      temperature_2m_min
      precipitation_probability_max
      sunrise
      sunset
    ].freeze

    # WMO weather codes mapped to descriptions and icons
    WEATHER_CODES = {
      0 => { description: "Clear sky", icon: "sun" },
      1 => { description: "Mainly clear", icon: "sun" },
      2 => { description: "Partly cloudy", icon: "cloud-sun" },
      3 => { description: "Overcast", icon: "cloud" },
      45 => { description: "Foggy", icon: "cloud-fog" },
      48 => { description: "Rime fog", icon: "cloud-fog" },
      51 => { description: "Light drizzle", icon: "cloud-drizzle" },
      53 => { description: "Moderate drizzle", icon: "cloud-drizzle" },
      55 => { description: "Dense drizzle", icon: "cloud-drizzle" },
      61 => { description: "Slight rain", icon: "cloud-rain" },
      63 => { description: "Moderate rain", icon: "cloud-rain" },
      65 => { description: "Heavy rain", icon: "cloud-rain-heavy" },
      66 => { description: "Freezing rain", icon: "cloud-rain" },
      67 => { description: "Heavy freezing rain", icon: "cloud-rain-heavy" },
      71 => { description: "Slight snow", icon: "cloud-snow" },
      73 => { description: "Moderate snow", icon: "cloud-snow" },
      75 => { description: "Heavy snow", icon: "cloud-snow" },
      77 => { description: "Snow grains", icon: "cloud-snow" },
      80 => { description: "Slight showers", icon: "cloud-rain" },
      81 => { description: "Moderate showers", icon: "cloud-rain" },
      82 => { description: "Violent showers", icon: "cloud-rain-heavy" },
      85 => { description: "Slight snow showers", icon: "cloud-snow" },
      86 => { description: "Heavy snow showers", icon: "cloud-snow" },
      95 => { description: "Thunderstorm", icon: "cloud-lightning" },
      96 => { description: "Thunderstorm with hail", icon: "cloud-lightning-rain" },
      99 => { description: "Thunderstorm with heavy hail", icon: "cloud-lightning-rain" }
    }.freeze

    class << self
      def fetch_weather(latitude:, longitude:, temperature_unit: "fahrenheit")
        unit_param = temperature_unit == "celsius" ? "celsius" : "fahrenheit"

        params = {
          latitude: latitude,
          longitude: longitude,
          current: "temperature_2m,relative_humidity_2m,weather_code,wind_speed_10m,apparent_temperature",
          hourly: HOURLY_PARAMS.join(","),
          daily: DAILY_PARAMS.join(","),
          temperature_unit: unit_param,
          wind_speed_unit: "mph",
          precipitation_unit: "inch",
          timezone: "auto",
          forecast_days: 10,
          forecast_hours: 24
        }

        response = make_request(params)
        return nil unless response

        enrich_with_descriptions(response)
      end

      # Fetch weather for all configured locations (primary + additional).
      # Returns nil if the primary location fetch fails entirely.
      def fetch_all
        Rails.cache.fetch("weatherbox:weather_all", expires_in: Weatherbox::Constants::RESPONSE_CACHE_TTL) do
          settings = Weatherbox::Settings.load
          unit = settings[:weather][:temperature_unit]

          primary = settings[:global][:location]
          primary_weather = fetch_weather(
            latitude: primary[:latitude],
            longitude: primary[:longitude],
            temperature_unit: unit
          )

          # If primary fetch failed, return nil so the controller can respond with an error
          next nil if primary_weather.nil?

          {
            primary: { location: primary, weather: primary_weather },
            additional: settings[:weather][:additional_locations].map do |loc|
              {
                location: loc,
                weather: fetch_weather(
                  latitude: loc[:latitude],
                  longitude: loc[:longitude],
                  temperature_unit: unit
                )
              }
            end
          }
        end
      end

      private

      def make_request(params)
        uri = URI(OPEN_METEO_BASE)
        uri.query = URI.encode_www_form(params)

        response = Net::HTTP.get_response(uri)
        return nil unless response.is_a?(Net::HTTPSuccess)

        JSON.parse(response.body, symbolize_names: true)
      rescue StandardError => e
        Rails.logger.error("WeatherService request failed: #{e.message}")
        nil
      end

      # Adds human-readable descriptions to weather code fields
      def enrich_with_descriptions(data)
        if data[:current] && data[:current][:weather_code]
          code = data[:current][:weather_code]
          data[:current][:weather_description] = WEATHER_CODES.dig(code, :description) || "Unknown"
          data[:current][:weather_icon] = WEATHER_CODES.dig(code, :icon) || "question"
        end

        data
      end
    end
  end
end
