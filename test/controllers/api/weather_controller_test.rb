require "test_helper"
require "minitest/mock"

class Api::WeatherControllerTest < ActionDispatch::IntegrationTest
  test "GET /api/weather returns JSON" do
    get api_weather_index_path

    # May return 200 (cached/live data) or 503 (API unreachable)
    assert_includes [200, 503], response.status
    json = JSON.parse(response.body)
    assert json.is_a?(Hash)
  end

  test "GET /api/weather returns error message when API is unreachable" do
    # Stub the service to return nil (simulating API failure)
    Weatherbox::WeatherService.stub(:fetch_all, nil) do
      Rails.cache.delete("weather_all")
      get api_weather_index_path

      assert_response :service_unavailable
      json = JSON.parse(response.body)
      assert json.key?("error")
    end
  end

  test "GET /api/weather returns weather data structure when available" do
    mock_data = {
      primary: {
        location: { name: "Test City", latitude: 0.0, longitude: 0.0 },
        weather: { current: { temperature_2m: 72 } }
      },
      additional: []
    }

    Weatherbox::WeatherService.stub(:fetch_all, mock_data) do
      Rails.cache.delete("weather_all")
      get api_weather_index_path

      assert_response :success
      json = JSON.parse(response.body)
      assert json.key?("primary")
      assert_equal "Test City", json.dig("primary", "location", "name")
    end
  end
end
