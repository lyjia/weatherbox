module Api
  class WeatherController < BaseController
    def index
      # Try cached data first
      weather_data = Rails.cache.read("weather_all")

      # Fetch fresh data if cache is empty
      if weather_data.nil?
        weather_data = Weatherbox::WeatherService.fetch_all
        # Only cache successful results
        Rails.cache.write("weather_all", weather_data, expires_in: cache_duration) if weather_data
      end

      if weather_data
        render json: weather_data
      else
        render json: { error: "Unable to fetch weather data. Ensure the server has internet access." },
               status: :service_unavailable
      end
    end

    private

    def cache_duration
      minutes = Weatherbox::Settings.load.dig(:weather, :update_interval_minutes) || 30
      minutes.minutes
    end
  end
end
