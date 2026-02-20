require "test_helper"
require "fileutils"
require "json"

class Weatherbox::CalendarServiceTest < ActiveSupport::TestCase
  TEMP_SETTINGS_PATH = Rails.root.join("tmp", "test_settings.json")

  setup do
    @original_path = Weatherbox::Settings::SETTINGS_PATH
    Weatherbox::Settings.send(:remove_const, :SETTINGS_PATH)
    Weatherbox::Settings.const_set(:SETTINGS_PATH, TEMP_SETTINGS_PATH)
    FileUtils.rm_f(TEMP_SETTINGS_PATH)
    Rails.cache.clear
  end

  teardown do
    FileUtils.rm_f(TEMP_SETTINGS_PATH)
    Weatherbox::Settings.send(:remove_const, :SETTINGS_PATH)
    Weatherbox::Settings.const_set(:SETTINGS_PATH, @original_path)
  end

  test "fetch_events returns nil when google_calendar_id is not configured" do
    Weatherbox::Settings.load # creates defaults (calendar_id is nil)

    result = Weatherbox::CalendarService.fetch_events

    assert_nil result
  end

  test "fetch_events returns nil when calendar_id is set but no auth is configured" do
    Weatherbox::Settings.load
    Weatherbox::Settings.update(calendar: { google_calendar_id: "test@example.com" })

    result = Weatherbox::CalendarService.fetch_events

    assert_nil result
  end

  test "normalize_event detects all-day events" do
    all_day_item = {
      summary: "Team Offsite",
      start: { date: "2026-02-20" },
      end: { date: "2026-02-21" },
      colorId: "1",
      location: "Office"
    }

    normalized = Weatherbox::CalendarService.send(:normalize_event, all_day_item)

    assert_equal true, normalized[:all_day]
    assert_equal "2026-02-20", normalized[:start]
    assert_equal "2026-02-21", normalized[:end]
    assert_equal "Team Offsite", normalized[:summary]
    assert_equal "1", normalized[:color_id]
    assert_equal "Office", normalized[:location]
  end

  test "normalize_event detects timed events" do
    timed_item = {
      summary: "Standup",
      start: { dateTime: "2026-02-20T09:00:00-08:00" },
      end: { dateTime: "2026-02-20T09:30:00-08:00" },
      colorId: "2",
      location: nil
    }

    normalized = Weatherbox::CalendarService.send(:normalize_event, timed_item)

    assert_equal false, normalized[:all_day]
    assert_equal "2026-02-20T09:00:00-08:00", normalized[:start]
    assert_equal "2026-02-20T09:30:00-08:00", normalized[:end]
    assert_equal "Standup", normalized[:summary]
  end

  test "normalize_event uses fallback summary for untitled events" do
    item = { start: { date: "2026-02-20" }, end: { date: "2026-02-21" } }

    normalized = Weatherbox::CalendarService.send(:normalize_event, item)

    assert_equal "(No title)", normalized[:summary]
  end
end
