module Api
  class CalendarController < BaseController
    def index
      calendar_data = Rails.cache.read("calendar_events")

      if calendar_data.nil?
        calendar_data = Weatherbox::CalendarService.fetch_events
        Rails.cache.write("calendar_events", calendar_data, expires_in: cache_duration) if calendar_data
      end

      if calendar_data
        render json: calendar_data
      else
        render json: { error: "Unable to fetch calendar data. Check calendar configuration in settings.json." },
               status: :service_unavailable
      end
    end

    private

    def cache_duration
      minutes = Weatherbox::Settings.load.dig(:calendar, :update_interval_minutes) || 5
      minutes.minutes
    end
  end
end
