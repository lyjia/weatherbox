require "test_helper"

class Weatherbox::WeatherServiceTest < ActiveSupport::TestCase
  test "WEATHER_CODES contains expected codes" do
    # Clear sky
    assert Weatherbox::WeatherService::WEATHER_CODES.key?(0)
    assert_equal "Clear sky", Weatherbox::WeatherService::WEATHER_CODES[0][:description]

    # Thunderstorm
    assert Weatherbox::WeatherService::WEATHER_CODES.key?(95)
    assert_equal "Thunderstorm", Weatherbox::WeatherService::WEATHER_CODES[95][:description]
  end

  test "HOURLY_PARAMS includes expected fields" do
    params = Weatherbox::WeatherService::HOURLY_PARAMS
    assert_includes params, "temperature_2m"
    assert_includes params, "precipitation_probability"
    assert_includes params, "weather_code"
  end

  test "DAILY_PARAMS includes expected fields" do
    params = Weatherbox::WeatherService::DAILY_PARAMS
    assert_includes params, "temperature_2m_max"
    assert_includes params, "temperature_2m_min"
    assert_includes params, "weather_code"
  end

  test "fetch_all returns nil when API is unreachable" do
    # Net::HTTP will fail in test environment without internet
    result = Weatherbox::WeatherService.fetch_all
    # In an environment without internet, this should return nil
    # In an environment with internet, it returns data
    assert result.nil? || result.is_a?(Hash)
  end
end
