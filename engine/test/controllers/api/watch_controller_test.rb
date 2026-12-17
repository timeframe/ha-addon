# frozen_string_literal: true

require "test_helper"

class Api::WatchControllerTest < ActionDispatch::IntegrationTest
  # Only the cloud app (timeframe.app) routes the watch API.
  with_routing do |set|
    set.draw do
      namespace :api, defaults: {format: :json} do
        post "watch/pairing", to: "watch#create"
        get "watch/pairing", to: "watch#pairing"
        get "watch/content", to: "watch#content"
      end
    end
  end

  def setup
    PendingDevice.where(model: "apple_watch").destroy_all
    Device.where(model: "apple_watch").destroy_all
  end

  def auth(token)
    {"Authorization" => "Bearer #{token}"}
  end

  test "create starts MAC-less watch pairing" do
    post "/api/watch/pairing"

    assert_response :created
    json = JSON.parse(response.body)
    assert_match(/\A\d{6}\z/, json["pairing_code"])
    assert json["pairing_token"].present?
    assert json["expires_at"].present?
    assert_equal "http://www.example.com/", json["pair_url"]
    assert_equal 5, json["poll_interval_seconds"]

    pending = PendingDevice.find_by_pairing_token(json["pairing_token"])
    assert_equal "apple_watch", pending.model
    assert_nil pending.mac_address
  end

  test "pair_url is configurable per host app" do
    Api::WatchController.pair_path = "/dashboard"
    post "/api/watch/pairing"

    assert_equal "http://www.example.com/dashboard", JSON.parse(response.body)["pair_url"]
  ensure
    Api::WatchController.pair_path = "/"
  end

  test "pairing poll is pending until claimed, then returns the device token once" do
    pending = PendingDevice.create_for_watch!
    token = pending.pairing_token

    get "/api/watch/pairing", headers: auth(token)
    assert_response :accepted
    assert_equal "pending", JSON.parse(response.body)["status"]

    device = pending.claim!(location: test_location, name: "test_watch_poll")
    get "/api/watch/pairing", headers: auth(token)

    assert_response :success
    json = JSON.parse(response.body)
    assert_equal "paired", json["status"]
    assert_equal device.id, json["device_id"]
    assert_equal "test_watch_poll", json["device_name"]
    assert_equal test_location.time_zone, json["timezone"]
    assert_equal device, Device.authenticate_watch_token(json["device_token"])

    get "/api/watch/pairing", headers: auth(token)
    assert_response :gone
  end

  test "pairing poll returns gone for unknown or expired tokens" do
    get "/api/watch/pairing"
    assert_response :gone

    get "/api/watch/pairing", headers: auth("nope")
    assert_response :gone

    get "/api/watch/pairing", headers: auth("#{PendingDevice.create_for_watch!.id}.nope")
    assert_response :gone

    pending = PendingDevice.create_for_watch!
    pending.update_column(:created_at, 2.hours.ago)
    get "/api/watch/pairing", headers: auth(pending.pairing_token)

    assert_response :gone
    assert_equal "expired", JSON.parse(response.body)["status"]
    refute PendingDevice.exists?(pending.id)
  end

  test "content requires a valid device token" do
    get "/api/watch/content"
    assert_response :unauthorized

    get "/api/watch/content", headers: auth("nope")
    assert_response :unauthorized
  end

  test "content returns v1 watch json with etag support" do
    device = Device.create!(name: "test_watch_content", model: "apple_watch", location: test_location)
    token = device.issue_watch_token!

    get "/api/watch/content", headers: auth(token)

    assert_response :success
    json = JSON.parse(response.body)
    assert_equal 1, json["version"]
    assert_equal "test_watch_content", json["device_name"]
    assert json.key?("day_groups")
    assert device.reload.last_connection_at.present?

    etag = response.headers["ETag"]
    assert etag.present?
    get "/api/watch/content", headers: auth(token).merge("If-None-Match" => etag)
    assert_response :not_modified

    device.revoke_watch_token!
    get "/api/watch/content", headers: auth(token)
    assert_response :unauthorized
  end
end
