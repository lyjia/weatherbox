module Api
  class WeatherController < BaseController
    def index
      weather_data = Weatherbox::WeatherService.fetch_all

      if weather_data
        render json: weather_data
      else
        render json: { error: "Unable to fetch weather data. Ensure the server has internet access." },
               status: :service_unavailable
      end
    end
  end
end
