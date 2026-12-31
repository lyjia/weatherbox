require "ipaddr"

module Weatherbox
  # TLS listener settings read from environment variables.
  #
  # Plain Ruby (no Rails dependencies) so that both config/puma.rb, which Puma
  # evaluates outside of Rails, and config/environments/production.rb can share
  # the same variable names and defaults.
  module TlsEnv
    CERT_PATH_VAR = "WEATHERBOX_TLS_CERT"
    KEY_PATH_VAR = "WEATHERBOX_TLS_KEY"
    TLS_PORT_VAR = "WEATHERBOX_TLS_PORT"
    HTTP_PORT_VAR = "WEATHERBOX_HTTP_PORT"

    # Listen on all IPv4 interfaces.
    BIND_HOST = "0.0.0.0"

    DEFAULT_TLS_PORT = 443
    DEFAULT_HTTP_PORT = 80

    module_function

    # TLS is enabled only when both the certificate and key paths are provided.
    def enabled?
      !cert_path.nil? && !key_path.nil?
    end

    def cert_path
      env_value(CERT_PATH_VAR)
    end

    def key_path
      env_value(KEY_PATH_VAR)
    end

    def tls_port
      Integer(env_value(TLS_PORT_VAR) || DEFAULT_TLS_PORT)
    end

    def http_port
      Integer(env_value(HTTP_PORT_VAR) || DEFAULT_HTTP_PORT)
    end

    # True if the address is an IPv4 or IPv6 loopback address, including
    # IPv4-mapped IPv6 (::ffff:127.0.0.1). Invalid or missing input is false.
    def loopback_address?(address)
      IPAddr.new(address.to_s).loopback?
    rescue IPAddr::Error
      false
    end

    # Returns the variable's value, treating unset and empty values alike as nil.
    def env_value(name)
      value = ENV[name]
      value unless value.nil? || value.empty?
    end
  end
end
