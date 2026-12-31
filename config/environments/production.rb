require "active_support/core_ext/integer/time"
require_relative "../../lib/weatherbox/tls_env"

Rails.application.configure do
  # Settings specified here will take precedence over those in config/application.rb.

  # Code is not reloaded between requests.
  config.enable_reloading = false

  # Eager load code on boot for better performance and memory savings (ignored by Rake tasks).
  config.eager_load = true

  # Full error reports are disabled.
  config.consider_all_requests_local = false

  # Turn on fragment caching in view templates.
  config.action_controller.perform_caching = true

  # Cache assets for far-future expiry since they are all digest stamped.
  config.public_file_server.headers = { "cache-control" => "public, max-age=#{1.year.to_i}" }

  # Enable serving of images, stylesheets, and JavaScripts from an asset server.
  # config.asset_host = "http://assets.example.com"

  # Puma terminates TLS itself (see config/puma.rb), so the request scheme is accurate.
  # Assuming SSL would make plain HTTP requests look secure, and force_ssl would never redirect them.
  config.assume_ssl = false

  # Force all access to the app over SSL, use Strict-Transport-Security, and use secure cookies.
  config.force_ssl = true

  # Loopback clients, such as a kiosk browser on the same machine, get plain HTTP
  # without a certificate; all other plain-HTTP clients are redirected to HTTPS.
  # The peer address comes from REMOTE_ADDR rather than remote_ip, because
  # remote_ip trusts X-Forwarded-For, which any LAN client could spoof.
  # The redirect targets the port Puma serves TLS on, when it is not the HTTPS default.
  ssl_redirect = {
    exclude: ->(request) { Weatherbox::TlsEnv.loopback_address?(request.get_header("REMOTE_ADDR")) }
  }
  if Weatherbox::TlsEnv.tls_port != Weatherbox::TlsEnv::DEFAULT_TLS_PORT
    ssl_redirect[:port] = Weatherbox::TlsEnv.tls_port
  end
  config.ssl_options = { redirect: ssl_redirect }

  # Skip http-to-https redirect for the default health check endpoint.
  # config.ssl_options = { redirect: { exclude: ->(request) { request.path == "/up" } } }

  # Log to STDOUT with the current request id as a default log tag.
  config.log_tags = [ :request_id ]
  config.logger   = ActiveSupport::TaggedLogging.logger(STDOUT)

  # Change to "debug" to log everything (including potentially personally-identifiable information!)
  config.log_level = ENV.fetch("RAILS_LOG_LEVEL", "info")

  # Prevent health checks from clogging up the logs.
  config.silence_healthcheck_path = "/up"

  # Don't log any deprecations.
  config.active_support.report_deprecations = false

  # Replace the default in-process memory cache store with a durable alternative.
  # config.cache_store = :mem_cache_store

  # Enable locale fallbacks for I18n (makes lookups for any locale fall back to
  # the I18n.default_locale when a translation cannot be found).
  config.i18n.fallbacks = true

  # Do not dump schema after migrations.
  config.active_record.dump_schema_after_migration = false

  # Only use :id for inspections in production.
  config.active_record.attributes_for_inspect = [ :id ]

  # Enable DNS rebinding protection and other `Host` header attacks.
  # config.hosts = [
  #   "example.com",     # Allow requests from example.com
  #   /.*\.example\.com/ # Allow requests from subdomains like `www.example.com`
  # ]
  #
  # Skip DNS rebinding protection for the default health check endpoint.
  # config.host_authorization = { exclude: ->(request) { request.path == "/up" } }
end
