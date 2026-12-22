# frozen_string_literal: true

require "test_helper"

class TrmnlPluginDeviceTest < Minitest::Test
  def setup
    Device.where(model: "trmnl_plugin").destroy_all
  end

  def test_trmnl_plugin_is_a_billing_free_unpaired_model_hidden_from_hardware_lists
    plugin = Device.create!(name: "test_plugin_#{SecureRandom.hex(3)}", model: "trmnl_plugin", location: test_location)

    assert plugin.trmnl_plugin?
    assert plugin.billing_free?
    refute plugin.pairing_code_device?
    refute plugin.screenshotted?
    refute plugin.watch?
    assert_equal "trmnl", plugin.active_template
    refute Device::USER_SELECTABLE_MODELS.key?("trmnl_plugin")
    refute Device.trmnl_plugin_enabled
  end

  def test_trmnl_plugin_token_authenticates_only_trmnl_plugins
    plugin = Device.create!(name: "test_plugin_#{SecureRandom.hex(3)}", model: "trmnl_plugin", location: test_location)
    token = plugin.issue_api_token!

    assert_equal plugin, Device.authenticate_trmnl_plugin_token(token)
    assert_nil Device.authenticate_watch_token(token)
    assert_nil Device.authenticate_trmnl_plugin_token("wrong")
    assert_nil Device.authenticate_trmnl_plugin_token(nil)
  end
end
