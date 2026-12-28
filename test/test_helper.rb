# frozen_string_literal: true

# Fail the test suite on any Ruby warnings or deprecation notices
module WarningBackstop
  def warn(message, *args, **kwargs)
    raise "Unexpected warning: #{message}" unless caller_locations.any? { |l| l.path.include?("/gems/") }
    super
  end
end
Warning.extend(WarningBackstop)

require "simplecov"
SimpleCov.start do
  command_name "tests"
  enable_coverage :branch

  # Infrastructure code that requires external services or hardware
  skip "config/initializers/"
  skip "config/application.rb"
  skip "app/lib/device_broadcaster.rb"
  skip "app/channels/"
  skip "app/models/account_user.rb"

  # Controllers with complex session/auth dependencies tested at integration level
  skip "app/controllers/setup_controller.rb"
  skip "app/controllers/token_devices_controller.rb"
  skip "app/controllers/signed_screenshots_controller.rb"
  skip "app/controllers/application_controller.rb"
  skip "app/controllers/devices_controller.rb"

  skip "app/models/timeframe_config.rb"
  skip "test/"
end
SimpleCov.minimum_coverage line: 100, branch: 95

ENV["RAILS_ENV"] = "test"
require File.expand_path("../../config/environment", __FILE__)
require "minitest/autorun"
require "minitest/mock"
require "active_support/testing/time_helpers"
require "vcr"

VCR.configure do |config|
  config.cassette_library_dir = "test/vcr_cassettes"
  config.hook_into :webmock
  config.ignore_localhost = true
end

DEFAULT_TEST_CONFIG = {
  latitude: 38.4937,
  longitude: -98.7675,
  time_zone: "America/Chicago",
  unit_system: {
    temperature: "°F",
    wind_speed: "mph",
    accumulated_precipitation: "in"
  }
}.freeze

def seed_home_assistant_config!
  Rails.cache.write(
    "#{DEPLOY_TIME}#{HomeAssistantApi::CONFIG_DOMAIN}",
    {
      last_fetched_at: Time.now.utc,
      response: DEFAULT_TEST_CONFIG
    }.to_json
  )
end

seed_home_assistant_config!

module HomeAssistantConfigCacheSetup
  def before_setup
    seed_home_assistant_config!
    super
  end
end

Minitest::Test.prepend(HomeAssistantConfigCacheSetup)

def test_user
  @test_user ||= begin
    account = Account.find_or_create_by!(name: "Test")
    user = User.find_or_create_by!(email: "test@timeframe.local")
    user.accounts << account unless user.accounts.include?(account)
    account.locations.find_or_create_by!(name: "Test Location") do |l|
      l.latitude = 38.4937
      l.longitude = -98.7675
      l.time_zone = "America/Chicago"
    end
    user
  end
end

def test_location
  @test_location ||= test_user.accounts.first.locations.first
end

def new_test_api(config = nil)
  store = ActiveSupport::Cache::MemoryStore.new
  api = HomeAssistantApi.new(config || TimeframeConfig.new, store: store)
  api.seed_config(DEFAULT_TEST_CONFIG)
  api
end
