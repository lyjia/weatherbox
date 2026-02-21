require "net/http"
require "json"
require "openssl"
require "base64"

module Weatherbox
  # Fetches upcoming events from the Google Calendar API.
  # Supports two auth modes: API key (public calendars) or service account (private calendars).
  # Returns nil on failure or when not configured.
  class CalendarService
    CALENDAR_API_BASE = "https://www.googleapis.com/calendar/v3".freeze
    GOOGLE_TOKEN_URI = "https://oauth2.googleapis.com/token".freeze
    CALENDAR_SCOPE = "https://www.googleapis.com/auth/calendar.readonly".freeze
    EVENTS_LOOKAHEAD_DAYS = 7
    COLOR_CACHE_TTL = 7.days
    TOKEN_CACHE_TTL = 50.minutes # Tokens last ~60 min; refresh early

    class << self
      # Returns { events: [...], colors: {...} } or nil if not configured / on failure.
      def fetch_events
        Rails.cache.fetch("weatherbox:calendar_events", expires_in: Weatherbox::Constants::RESPONSE_CACHE_TTL) do
          settings = Weatherbox::Settings.load[:calendar]
          calendar_id = settings[:google_calendar_id]
          next nil if calendar_id.nil?

          auth = resolve_auth(settings)
          next nil if auth.nil?

          events = fetch_event_list(calendar_id, auth)
          next nil if events.nil?

          colors = fetch_colors(auth)

          { events: events, colors: colors }
        end
      end

      private

      # Determines auth mode and returns a hash with either :api_key or :access_token.
      def resolve_auth(settings)
        if settings[:google_service_account_file].present?
          token = obtain_service_account_token(settings[:google_service_account_file])
          return nil if token.nil?
          { access_token: token }
        elsif settings[:google_calendar_api_key].present?
          { api_key: settings[:google_calendar_api_key] }
        end
      end

      # Builds a JWT, exchanges it for an access token, and caches the result.
      def obtain_service_account_token(credentials_path)
        cached = Rails.cache.read("google_calendar_token")
        return cached if cached.present?

        credentials = JSON.parse(File.read(credentials_path), symbolize_names: true)
        now = Time.now.to_i

        header = { alg: "RS256", typ: "JWT" }
        payload = {
          iss: credentials[:client_email],
          scope: CALENDAR_SCOPE,
          aud: credentials[:token_uri] || GOOGLE_TOKEN_URI,
          iat: now,
          exp: now + 3600
        }

        signing_input = [encode64(header.to_json), encode64(payload.to_json)].join(".")
        key = OpenSSL::PKey::RSA.new(credentials[:private_key])
        signature = key.sign("SHA256", signing_input)
        jwt = "#{signing_input}.#{encode64(signature)}"

        token_uri = URI(credentials[:token_uri] || GOOGLE_TOKEN_URI)
        token_response = Net::HTTP.post_form(token_uri, {
          grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
          assertion: jwt
        })

        return nil unless token_response.is_a?(Net::HTTPSuccess)

        token = JSON.parse(token_response.body)["access_token"]
        Rails.cache.write("google_calendar_token", token, expires_in: TOKEN_CACHE_TTL)
        token
      rescue StandardError => e
        Rails.logger.error("CalendarService token exchange failed: #{e.message}")
        nil
      end

      # Fetches the event list for the next EVENTS_LOOKAHEAD_DAYS days.
      def fetch_event_list(calendar_id, auth)
        now = Time.now.utc
        params = {
          timeMin: now.iso8601,
          timeMax: (now + EVENTS_LOOKAHEAD_DAYS.days).iso8601,
          singleEvents: true,
          orderBy: "startTime",
          maxResults: 100
        }

        response = api_get("/calendars/#{ERB::Util.url_encode(calendar_id)}/events", params, auth)
        return nil if response.nil?

        (response[:items] || []).map { |item| normalize_event(item) }
      end

      # Fetches the Google Calendar color palette (cached for 7 days).
      def fetch_colors(auth)
        cached = Rails.cache.read("google_calendar_colors")
        return cached if cached.present?

        response = api_get("/colors", {}, auth)
        return {} if response.nil?

        colors = response[:event] || {}
        Rails.cache.write("google_calendar_colors", colors, expires_in: COLOR_CACHE_TTL)
        colors
      end

      # Normalizes a raw Google Calendar event item to a consistent shape.
      def normalize_event(item)
        all_day = item.dig(:start, :date).present?
        {
          summary: item[:summary] || "(No title)",
          start: all_day ? item.dig(:start, :date) : item.dig(:start, :dateTime),
          end: all_day ? item.dig(:end, :date) : item.dig(:end, :dateTime),
          all_day: all_day,
          color_id: item[:colorId],
          location: item[:location]
        }
      end

      # Makes a GET request to the Google Calendar API with the appropriate auth.
      def api_get(path, params, auth)
        uri = URI("#{CALENDAR_API_BASE}#{path}")
        params[:key] = auth[:api_key] if auth[:api_key]
        uri.query = URI.encode_www_form(params) unless params.empty?

        request = Net::HTTP::Get.new(uri)
        request["Authorization"] = "Bearer #{auth[:access_token]}" if auth[:access_token]

        response = Net::HTTP.start(uri.hostname, uri.port, use_ssl: true) do |http|
          http.request(request)
        end

        return nil unless response.is_a?(Net::HTTPSuccess)

        JSON.parse(response.body, symbolize_names: true)
      rescue StandardError => e
        Rails.logger.error("CalendarService API request failed: #{e.message}")
        nil
      end

      # URL-safe Base64 encoding without padding (per JWT spec).
      def encode64(data)
        Base64.urlsafe_encode64(data, padding: false)
      end
    end
  end
end
