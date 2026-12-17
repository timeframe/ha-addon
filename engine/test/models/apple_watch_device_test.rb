# frozen_string_literal: true

require "test_helper"

class AppleWatchDeviceTest < Minitest::Test
  def setup
    PendingDevice.where(model: "apple_watch").destroy_all
    Device.where(model: "apple_watch").destroy_all
  end

  def create_watch!(**attrs)
    Device.create!({name: "test_watch_#{SecureRandom.hex(3)}", model: "apple_watch", location: test_location}.merge(attrs))
  end

  def test_watch_model_matches_mira_pro_content_and_is_billing_free
    watch = create_watch!

    assert watch.watch?
    assert watch.billing_free?
    assert watch.mira_pro_content?
    refute watch.screenshotted?
    refute watch.realtime_display?
    assert_nil watch.mac_address
    assert_equal "watch", watch.active_template
    assert_equal [422, 514], [watch.display_width, watch.display_height]
    assert_includes Device::WATCH_MODELS, "apple_watch"
    refute_includes Device::PURCHASABLE_MODELS, "apple_watch"

    mira = Device.new(model: "boox_mira_pro")
    refute mira.watch?
    refute mira.billing_free?
    assert mira.mira_pro_content?
    refute Device.new(model: "boox_mira").mira_pro_content?
  end

  def test_watch_gets_minutely_and_uv_defaults
    watch = create_watch!

    assert watch.minutely_precip_enabled?
    assert watch.uv_warning_enabled?
    watch.configuration = {"show_minutely_precip" => "false", "show_uv_warning" => "false"}
    refute watch.minutely_precip_enabled?
    refute watch.uv_warning_enabled?
  end

  def test_watch_token_issue_authenticate_and_revoke
    watch = create_watch!
    token = watch.issue_watch_token!

    assert_equal watch, Device.authenticate_watch_token(token)
    assert_nil Device.authenticate_watch_token("wrong")
    assert_nil Device.authenticate_watch_token(nil)

    watch.revoke_watch_token!
    assert_nil Device.authenticate_watch_token(token)
  end

  def test_watch_token_requires_watch_model
    watch = create_watch!
    token = watch.issue_watch_token!
    watch.update_columns(model: "boox_mira_pro")

    assert_nil Device.authenticate_watch_token(token)
  end

  def test_create_for_watch_and_claim_creates_apple_watch_device
    pending = PendingDevice.create_for_watch!

    assert pending.watch?
    assert_nil pending.mac_address
    assert pending.pairing_token.present?
    assert_equal pending, PendingDevice.find_by_pairing_token(pending.pairing_token)
    assert_nil PendingDevice.find_by_pairing_token("#{pending.id}.wrong")
    assert_nil PendingDevice.find_by_pairing_token(pending.id.to_s)
    assert_nil PendingDevice.find_by_pairing_token(nil)
    assert_in_delta pending.created_at + PendingDevice::EXPIRY_DURATION, pending.expires_at, 1

    # Claim forms submit a hidden reTerminal model; a watch must stay a watch.
    device = pending.claim!(location: test_location, name: "test_watch_claim", model: "reterminal_e1001")

    assert_equal "apple_watch", device.model
    assert_nil device.mac_address
    # The pairing secret never becomes the device credential.
    assert_nil device.api_key
    assert_nil Device.authenticate_watch_token(pending.pairing_token.split(".", 2).last)
    refute PendingDevice.new(model: "trmnl_og").watch?
  end

  def test_exchange_watch_token_returns_token_once
    pending = PendingDevice.create_for_watch!
    device = pending.claim!(location: test_location, name: "test_watch_exchange")

    token = pending.exchange_watch_token!

    assert_equal device, Device.authenticate_watch_token(token)
    assert_nil pending.reload.pairing_token
    assert_nil PendingDevice.find_by_pairing_token("#{pending.id}.#{token}")
    assert_equal device, pending.claimed_device
  end

  def test_link_to_watch_rotates_existing_watch_token
    device = create_watch!
    old_token = device.issue_watch_token!
    pending = PendingDevice.create_for_watch!

    pending.link_to!(device)

    assert_nil Device.authenticate_watch_token(old_token)
    assert_nil device.reload.api_key
    assert_equal "apple_watch", device.model
  end

  def test_detach_hardware_revokes_watch_token
    device = create_watch!
    token = device.issue_watch_token!

    device.detach_hardware!

    assert_nil Device.authenticate_watch_token(token)
  end

  def test_settings_options_offer_uv_warning_for_watch
    watch = create_watch!
    keys = DeviceSettingsOptions.call(watch).map { |option| option[:key] }

    assert_includes keys, "show_uv_warning"
    assert_includes keys, "show_minutely_precip"
  end
end
