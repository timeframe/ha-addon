# frozen_string_literal: true

require "test_helper"

class Api::TrmnlPluginControllerTest < ActionDispatch::IntegrationTest
  # Only the cloud app (timeframe.app) routes the TRMNL plugin API.
  with_routing do |set|
    set.draw do
      namespace :api, defaults: {format: :json} do
        get "trmnl_plugin/content", to: "trmnl_plugin#content"
      end
    end
  end

  def setup
    Device.where(model: %w[trmnl_plugin apple_watch]).destroy_all
  end

  test "content answers the device's content JSON for its token" do
    plugin = Device.create!(name: "Kitchen TRMNL", model: "trmnl_plugin", location: test_location)
    token = plugin.issue_api_token!

    get "/api/trmnl_plugin/content", headers: {"Authorization" => "Bearer #{token}"}

    assert_response :success
    json = JSON.parse(response.body)
    assert_equal 1, json["version"]
    assert_equal "Kitchen TRMNL", json["device_name"]
    assert_kind_of Array, json["day_groups"]
    assert plugin.reload.last_connection_at.present?
  end

  test "content rejects missing, wrong and watch tokens" do
    watch = Device.create!(name: "Wrist", model: "apple_watch", location: test_location)
    watch_token = watch.issue_watch_token!

    get "/api/trmnl_plugin/content"
    assert_response :unauthorized

    get "/api/trmnl_plugin/content", headers: {"Authorization" => "Bearer wrong"}
    assert_response :unauthorized

    get "/api/trmnl_plugin/content", headers: {"Authorization" => "Bearer #{watch_token}"}
    assert_response :unauthorized
  end
end
