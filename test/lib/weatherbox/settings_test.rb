require "test_helper"
require "fileutils"
require "json"

class Weatherbox::SettingsTest < ActiveSupport::TestCase
  TEMP_SETTINGS_PATH = Rails.root.join("tmp", "test_settings.json")

  setup do
    # Stub the settings path to use a temp file
    @original_path = Weatherbox::Settings::SETTINGS_PATH
    Weatherbox::Settings.send(:remove_const, :SETTINGS_PATH)
    Weatherbox::Settings.const_set(:SETTINGS_PATH, TEMP_SETTINGS_PATH)
    FileUtils.rm_f(TEMP_SETTINGS_PATH)
  end

  teardown do
    Rails.cache.clear
    FileUtils.rm_f(TEMP_SETTINGS_PATH)
    Weatherbox::Settings.send(:remove_const, :SETTINGS_PATH)
    Weatherbox::Settings.const_set(:SETTINGS_PATH, @original_path)
  end

  test "load creates settings.json with defaults when file does not exist" do
    refute File.exist?(TEMP_SETTINGS_PATH)

    settings = Weatherbox::Settings.load

    assert File.exist?(TEMP_SETTINGS_PATH)
    assert_equal "Seattle, WA", settings[:global][:location][:name]
    assert_equal 47.6062, settings[:global][:location][:latitude]
    assert_equal "fahrenheit", settings[:weather][:temperature_unit]
  end

  test "load reads existing settings file" do
    custom = { global: { location: { name: "Portland, OR", latitude: 45.5, longitude: -122.6 } } }
    File.write(TEMP_SETTINGS_PATH, JSON.pretty_generate(custom))

    settings = Weatherbox::Settings.load

    assert_equal "Portland, OR", settings[:global][:location][:name]
    # Defaults are merged in for missing keys
    assert_equal "fahrenheit", settings[:weather][:temperature_unit]
  end

  test "update merges new values into existing settings" do
    Weatherbox::Settings.load # Create defaults

    updated = Weatherbox::Settings.update(weather: { temperature_unit: "celsius" })

    assert_equal "celsius", updated[:weather][:temperature_unit]
    # Original values preserved
    assert_equal "Seattle, WA", updated[:global][:location][:name]

    # Verify persisted to disk
    on_disk = JSON.parse(File.read(TEMP_SETTINGS_PATH), symbolize_names: true)
    assert_equal "celsius", on_disk[:weather][:temperature_unit]
  end

  test "load returns all expected top-level section keys" do
    settings = Weatherbox::Settings.load

    assert settings.key?(:global)
    assert settings.key?(:weather)
    assert settings.key?(:map)
    assert settings.key?(:calendar)
    assert settings.key?(:kiosk)
  end

  test "load returns expected keys within each section" do
    settings = Weatherbox::Settings.load

    assert settings[:global].key?(:location)
    assert settings[:weather].key?(:additional_locations)
    assert settings[:weather].key?(:update_interval_minutes)
    assert settings[:weather].key?(:temperature_unit)
    assert settings[:map].key?(:google_maps_api_key)
    assert settings[:map].key?(:zoom)
    assert settings[:calendar].key?(:world_clocks)
    assert settings[:calendar].key?(:google_calendar_id)
    assert settings[:calendar].key?(:google_calendar_api_key)
    assert settings[:calendar].key?(:google_service_account_file)
    assert settings[:calendar].key?(:update_interval_minutes)
    assert settings[:kiosk].key?(:display_output)
    assert settings[:kiosk].key?(:rotation)
    assert settings[:kiosk].key?(:url)
    assert settings[:kiosk].key?(:install_path)
    assert settings[:kiosk].key?(:kiosk_user)
    assert settings[:kiosk].key?(:app_user)
    assert settings[:kiosk].key?(:reboot_time)
  end

  test "calendar defaults have expected values for google integration keys" do
    settings = Weatherbox::Settings.load

    assert_nil settings[:calendar][:google_calendar_id]
    assert_nil settings[:calendar][:google_calendar_api_key]
    assert_nil settings[:calendar][:google_service_account_file]
    assert_equal 5, settings[:calendar][:update_interval_minutes]
  end

  test "defaults include expected additional locations" do
    settings = Weatherbox::Settings.load

    assert_kind_of Array, settings[:weather][:additional_locations]
    assert_equal 2, settings[:weather][:additional_locations].length
    names = settings[:weather][:additional_locations].map { |l| l[:name] }
    assert_includes names, "New York, NY"
    assert_includes names, "Los Angeles, CA"
  end

  test "defaults include expected world clocks" do
    settings = Weatherbox::Settings.load

    labels = settings[:calendar][:world_clocks].map { |wc| wc[:label] }
    assert_includes labels, "NYC"
    assert_includes labels, "London"
    assert_includes labels, "Tokyo"
  end

  test "kiosk defaults have expected values" do
    settings = Weatherbox::Settings.load

    assert_equal "auto", settings[:kiosk][:display_output]
    assert_equal "normal", settings[:kiosk][:rotation]
    assert_equal Weatherbox::Constants::KIOSK_DEFAULT_URL, settings[:kiosk][:url]
    assert_equal Weatherbox::Constants::KIOSK_INSTALL_PATH, settings[:kiosk][:install_path]
    assert_equal Weatherbox::Constants::KIOSK_DISPLAY_USER, settings[:kiosk][:kiosk_user]
    assert_equal Weatherbox::Constants::KIOSK_APP_USER, settings[:kiosk][:app_user]
    assert_equal Weatherbox::Constants::KIOSK_DEFAULT_REBOOT_TIME, settings[:kiosk][:reboot_time]
  end

  test "kiosk defaults can be overridden via settings file" do
    custom = { kiosk: { rotation: "left", display_output: "HDMI-1" } }
    File.write(TEMP_SETTINGS_PATH, JSON.pretty_generate(custom))

    settings = Weatherbox::Settings.load

    assert_equal "left", settings[:kiosk][:rotation]
    assert_equal "HDMI-1", settings[:kiosk][:display_output]
    # Non-overridden kiosk defaults preserved
    assert_equal Weatherbox::Constants::KIOSK_DEFAULT_URL, settings[:kiosk][:url]
  end
end
