require "test_helper"

class Weatherbox::TlsEnvTest < ActiveSupport::TestCase
  ENV_VARS = [
    Weatherbox::TlsEnv::CERT_PATH_VAR,
    Weatherbox::TlsEnv::KEY_PATH_VAR,
    Weatherbox::TlsEnv::TLS_PORT_VAR,
    Weatherbox::TlsEnv::HTTP_PORT_VAR
  ].freeze

  setup do
    @original_env = ENV.to_h.slice(*ENV_VARS)
    ENV_VARS.each { |name| ENV.delete(name) }
  end

  teardown do
    ENV_VARS.each { |name| ENV.delete(name) }
    ENV.update(@original_env)
  end

  test "disabled when neither cert nor key is set" do
    assert_not Weatherbox::TlsEnv.enabled?
  end

  test "disabled when only one of cert or key is set" do
    ENV[Weatherbox::TlsEnv::CERT_PATH_VAR] = "/etc/weatherbox/cert.pem"

    assert_not Weatherbox::TlsEnv.enabled?
  end

  test "disabled when cert and key are empty" do
    ENV[Weatherbox::TlsEnv::CERT_PATH_VAR] = ""
    ENV[Weatherbox::TlsEnv::KEY_PATH_VAR] = ""

    assert_not Weatherbox::TlsEnv.enabled?
  end

  test "enabled with paths when both cert and key are set" do
    ENV[Weatherbox::TlsEnv::CERT_PATH_VAR] = "/etc/weatherbox/cert.pem"
    ENV[Weatherbox::TlsEnv::KEY_PATH_VAR] = "/etc/weatherbox/key.pem"

    assert Weatherbox::TlsEnv.enabled?
    assert_equal "/etc/weatherbox/cert.pem", Weatherbox::TlsEnv.cert_path
    assert_equal "/etc/weatherbox/key.pem", Weatherbox::TlsEnv.key_path
  end

  test "ports fall back to defaults" do
    assert_equal Weatherbox::TlsEnv::DEFAULT_TLS_PORT, Weatherbox::TlsEnv.tls_port
    assert_equal Weatherbox::TlsEnv::DEFAULT_HTTP_PORT, Weatherbox::TlsEnv.http_port
  end

  test "ports are read from the environment as integers" do
    ENV[Weatherbox::TlsEnv::TLS_PORT_VAR] = "8443"
    ENV[Weatherbox::TlsEnv::HTTP_PORT_VAR] = "8080"

    assert_equal 8443, Weatherbox::TlsEnv.tls_port
    assert_equal 8080, Weatherbox::TlsEnv.http_port
  end

  test "invalid port raises" do
    ENV[Weatherbox::TlsEnv::TLS_PORT_VAR] = "not-a-port"

    assert_raises(ArgumentError) { Weatherbox::TlsEnv.tls_port }
  end

  test "loopback addresses are recognized" do
    [ "127.0.0.1", "::1", "::ffff:127.0.0.1" ].each do |address|
      assert Weatherbox::TlsEnv.loopback_address?(address), address
    end
  end

  test "non-loopback and invalid addresses are not loopback" do
    [ "192.168.1.10", "", nil, "garbage" ].each do |address|
      assert_not Weatherbox::TlsEnv.loopback_address?(address), address.inspect
    end
  end
end
