# frozen_string_literal: true

require "simplecov"
SimpleCov.start do
  command_name "tests"
  enable_coverage :branch
  skip "test/"
  skip "lib/"
  skip "config/"
  skip "app/channels/"
  skip "app/controllers/"
  skip "app/jobs/"
  skip "app/lib/screenshot_service.rb"
  skip "app/lib/visionect_protocol/proxy.rb"
  skip "app/lib/visionect_protocol/server.rb"
  skip "app/models/account_user.rb"
end
SimpleCov.minimum_coverage line: 100, branch: 95

ENV["RAILS_ENV"] = "test"
require File.expand_path("dummy/config/environment", __dir__) unless defined?(Rails) && Rails.application&.initialized?
require "minitest/autorun"
require "minitest/mock"
require "active_support/testing/time_helpers"

DEPLOY_TIME = Time.now.to_i unless defined?(DEPLOY_TIME)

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
