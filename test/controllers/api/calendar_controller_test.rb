require "test_helper"
require "minitest/mock"

class Api::CalendarControllerTest < ActionDispatch::IntegrationTest
  setup do
    Rails.cache.delete("calendar_events")
  end

  test "GET /api/calendar returns 503 when service returns nil" do
    Weatherbox::CalendarService.stub(:fetch_events, nil) do
      get api_calendar_index_path

      assert_response :service_unavailable
      json = JSON.parse(response.body)
      assert json.key?("error")
    end
  end

  test "GET /api/calendar returns 200 with event data" do
    mock_data = {
      events: [
        { summary: "Test Event", start: "2026-02-20T10:00:00Z", end: "2026-02-20T11:00:00Z",
          all_day: false, color_id: "1", location: nil }
      ],
      colors: { "1" => { background: "#a4bdfc", foreground: "#1d1d1d" } }
    }

    Weatherbox::CalendarService.stub(:fetch_events, mock_data) do
      get api_calendar_index_path

      assert_response :success
      json = JSON.parse(response.body)
      assert json.key?("events")
      assert json.key?("colors")
      assert_equal 1, json["events"].length
      assert_equal "Test Event", json["events"].first["summary"]
    end
  end

  test "GET /api/calendar serves cached data on subsequent requests" do
    # Test environment uses :null_store, so swap in a memory store for this test
    original_cache = Rails.cache
    Rails.cache = ActiveSupport::Cache::MemoryStore.new

    mock_data = {
      events: [{ summary: "Cached Event", start: "2026-02-20T10:00:00Z",
                 end: "2026-02-20T11:00:00Z", all_day: false, color_id: nil, location: nil }],
      colors: {}
    }

    # First request populates the cache
    Weatherbox::CalendarService.stub(:fetch_events, mock_data) do
      get api_calendar_index_path
      assert_response :success
    end

    # Second request should serve from cache (stub returns nil but cache has data)
    Weatherbox::CalendarService.stub(:fetch_events, nil) do
      get api_calendar_index_path
      assert_response :success
      json = JSON.parse(response.body)
      assert_equal "Cached Event", json["events"].first["summary"]
    end
  ensure
    Rails.cache = original_cache
  end
end
