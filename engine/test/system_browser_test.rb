# frozen_string_literal: true

require_relative "system_test_helper"

class SystemBrowserTest < Minitest::Test
  def test_rails_registers_the_shared_browser_options
    previous_driver = Capybara.current_driver
    ApplicationSystemTestCase.driver.use
    driver = Capybara.drivers[:cuprite].call(Rails.application)

    assert_equal [1280, 800], driver.options[:window_size]
    assert_equal true, driver.options[:headless]
    assert_equal false, driver.options[:pending_connection_errors]
    assert_equal 30, driver.options[:process_timeout]
    assert_equal 30, driver.options[:timeout]
  ensure
    Capybara.current_driver = previous_driver
  end

  def test_failed_browser_reset_does_not_reuse_the_stale_page
    driver = Capybara::Cuprite::Driver.new(Rails.application)
    driver.visit("data:text/html,<title>Before reset</title>")
    stale_page = driver.current_page

    driver.browser.contexts.stub(:reset, -> { raise Ferrum::DeadBrowserError }) do
      driver.reset!
    end

    driver.visit("data:text/html,<title>After reset</title>")
    refute_same stale_page, driver.current_page
    assert_equal "After reset", driver.title
  ensure
    driver&.quit
  end
end
