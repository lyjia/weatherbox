module Api
  class WeatherController < BaseController
    def index
      # Cache key includes temperature unit so a settings change invalidates stale data
      key = "weather_all:#{current_unit}"
      weather_data = Rails.cache.read(key)

      if weather_data.nil?
        weather_data = Weatherbox::WeatherService.fetch_all
        Rails.cache.write(key, weather_data, expires_in: cache_duration) if weather_data
      end

      if weather_data
        render json: weather_data
      else
        render json: { error: "Unable to fetch weather data. Ensure the server has internet access." },
               status: :service_unavailable
      end
    end

    private

    def settings
      @settings ||= Weatherbox::Settings.load
    end

    def current_unit
      settings.dig(:weather, :temperature_unit) || "fahrenheit"
    end

    def cache_duration
      minutes = settings.dig(:weather, :update_interval_minutes) || 30
      minutes.minutes
    end
  end
end
