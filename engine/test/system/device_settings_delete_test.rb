# frozen_string_literal: true

require_relative "../system_test_helper" unless defined?(ApplicationSystemTestCase)

class DeviceSettingsDeleteTest < ApplicationSystemTestCase
  def setup
    super
    PendingDevice.destroy_all
    Device.destroy_all
  end

  test "deleting a device from settings does not 404" do
    visit "/test_sign_in"
    assert_text "Add Device"

    device_name = "Delete Me #{SecureRandom.hex(4)}"
    form = first("#add-device-form")
    within(form) do
      fill_in "device_name", with: device_name
      select "Visionect Place & Play 13\"", from: "device_model"
      click_button "Add Device"
    end

    assert_text device_name

    # Adding a device now lands directly on its settings page. Visionect devices
    # render a second name_confirmation field (Regenerate URL), so target the
    # delete confirmation input specifically via its data hook.
    find("input[data-delete-input]").set(device_name)
    click_button "Delete Device"

    assert_current_path "/"
    assert_no_text "Routing Error"
    assert_text "deleted"
  end

  test "deleting a device whose name has an apostrophe" do
    visit "/test_sign_in"
    assert_text "Add Device"

    device_name = "Joel's Watch #{SecureRandom.hex(4)}"
    form = first("#add-device-form")
    within(form) do
      fill_in "device_name", with: device_name
      select "Visionect Place & Play 13\"", from: "device_model"
      click_button "Add Device"
    end

    assert_text device_name

    find("input[data-delete-input]").set(device_name)
    click_button "Delete Device"

    assert_current_path "/"
    assert_text "deleted"
  end

  test "fresh device cards show concise updated copy" do
    visit "/test_sign_in"
    assert_text "Add Device"

    device_name = "Fresh Device #{SecureRandom.hex(4)}"
    form = first("#add-device-form")
    within(form) do
      fill_in "device_name", with: device_name
      select "Visionect Place & Play 13\"", from: "device_model"
      click_button "Add Device"
    end

    assert_text device_name
    visit "/"
    assert_text "Updated <1m ago"
    assert_no_text "Updated less than a minute ago"
  end
end
