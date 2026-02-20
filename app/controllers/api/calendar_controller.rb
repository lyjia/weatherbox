module Api
  class CalendarController < BaseController
    def index
      calendar_data = Weatherbox::CalendarService.fetch_events

      if calendar_data
        render json: calendar_data
      else
        render json: { error: "Unable to fetch calendar data. Check calendar configuration in settings.json." },
               status: :service_unavailable
      end
    end
  end
end
