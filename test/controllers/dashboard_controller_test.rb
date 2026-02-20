require "test_helper"

class DashboardControllerTest < ActionDispatch::IntegrationTest
  test "GET / returns 200 and renders the app shell" do
    get root_path

    assert_response :success
    assert_includes response.body, "<weatherbox-app>"
    assert_includes response.body, "weatherbox-settings"
  end

  test "GET / includes settings JSON in the page" do
    get root_path

    assert_response :success
    # The settings JSON should contain the location data
    assert_includes response.body, "latitude"
    assert_includes response.body, "longitude"
  end

  test "GET / includes required JS component tags" do
    get root_path

    assert_response :success
    assert_includes response.body, "weather-panel"
    assert_includes response.body, "map-panel"
    assert_includes response.body, "calendar-panel"
    assert_includes response.body, "weatherbox-app"
  end
end
