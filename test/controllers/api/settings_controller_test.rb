require "test_helper"
require "json"

class Api::SettingsControllerTest < ActionDispatch::IntegrationTest
  test "GET /api/settings returns JSON with location data" do
    get api_settings_path

    assert_response :success
    json = JSON.parse(response.body)
    assert json.key?("global")
    assert json["global"].key?("location")
    assert json["global"]["location"].key?("name")
    assert json["global"]["location"].key?("latitude")
    assert json["global"]["location"].key?("longitude")
  end

  test "GET /api/settings returns all expected section keys" do
    get api_settings_path

    json = JSON.parse(response.body)
    %w[global weather map calendar].each do |key|
      assert json.key?(key), "Expected key '#{key}' in settings response"
    end
  end

  test "PATCH /api/settings updates settings" do
    patch api_settings_path,
          params: { weather: { temperature_unit: "celsius" } },
          as: :json

    assert_response :success
    json = JSON.parse(response.body)
    assert_equal "celsius", json["weather"]["temperature_unit"]
  end
end
