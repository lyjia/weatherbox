require "test_helper"
require "json"

class Api::SettingsControllerTest < ActionDispatch::IntegrationTest
  test "GET /api/settings returns JSON with location data" do
    get api_settings_path

    assert_response :success
    json = JSON.parse(response.body)
    assert json.key?("location")
    assert json["location"].key?("name")
    assert json["location"].key?("latitude")
    assert json["location"].key?("longitude")
  end

  test "GET /api/settings returns all expected keys" do
    get api_settings_path

    json = JSON.parse(response.body)
    %w[location additional_locations world_clocks
       weather_update_interval_minutes temperature_unit map_zoom].each do |key|
      assert json.key?(key), "Expected key '#{key}' in settings response"
    end
  end

  test "PATCH /api/settings updates settings" do
    patch api_settings_path,
          params: { temperature_unit: "celsius" },
          as: :json

    assert_response :success
    json = JSON.parse(response.body)
    assert_equal "celsius", json["temperature_unit"]
  end
end
