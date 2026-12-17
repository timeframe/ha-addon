# frozen_string_literal: true

require "test_helper"

class WatchComponentTest < ActiveSupport::TestCase
  test "renders sections in watch order without a date or clock" do
    html = render_watch(
      now_playing: {track: "Song", artist: "Artist"},
      current_temperature: "34°",
      weather_status: [{icon: "weather-snowy", label: nil}],
      minutely_precipitation_bars: [3, 50, 100],
      top_left: [{icon: "home-thermometer", label: "68°"}],
      top_right: [{icon: "air-filter", label: "AQI 42"}],
      banner: {title: "Winter storm warning", description: "Until <br>noon"},
      day_groups: [day_group]
    )

    order = %w[now_playing weather statuses banner day_group].map { |section| html.index(%(data-watch-section="#{section}")) }
    assert_equal order.sort, order
    assert html.index("68°") < html.index("AQI 42")
    assert_includes html, "mdi-weather-snowy"
    assert_equal 3, html.scan("tf-w-bar").size - 1
    assert_includes html, "height: 64px;\"></div>"
    assert_includes html, "Until \nnoon"
    assert_includes html, "Today"
    assert_includes html, "38° · 22°"
    assert_includes html, "Trash day"
    assert_includes html, "9–9:15a"
    assert_includes html, "Standup"
    refute_includes html, "Zoom"
    refute_includes html, "No Timeframe content yet."
  end

  test "shows an empty state and hides empty sections" do
    html = render_watch(now_playing: {track: "", artist: nil}, day_groups: [{day_name: "Today", date: Date.new(2026, 12, 7), show_daily: true, daily: [], periodic: []}])

    assert_includes html, "No Timeframe content yet."
    refute_includes html, "data-watch-section"
  end

  test "renders consolidated weather labels alongside their icons and preserves rotation" do
    long_label = "VeryLongWeatherLabel" * 20
    html = render_watch(
      current_temperature: "34°",
      weather_status: [
        {icon: "arrow-up", label: "12 mph", rotation: 90},
        {icon: "arrow-up", label: "Gusts <25 mph", rotation: 90},
        {icon: "weather-snowy", label: nil},
        {icon: "weather-sunny-alert", label: long_label}
      ],
      minutely_precipitation_bars: [50]
    )
    weather = Nokogiri::HTML.fragment(html).at_css('[data-watch-section="weather"]')
    items = weather.css(".tf-w-weather-status")

    assert_equal 3, items.size
    assert_equal "12 mph, Gusts <25 mph", items[0].at_css("span").text
    assert_equal "transform: rotate(90deg);", items[0].at_css("i.mdi-arrow-up")["style"]
    assert items[1].at_css("i.mdi-weather-snowy")
    assert_nil items[1].at_css("span")
    assert_equal long_label, items[2].at_css("span").text
    assert_equal "tf-w-temp", weather.at_css(".tf-w-weather-line").element_children.first["class"]
    assert_equal "tf-w-chart", weather.element_children.last["class"]
  end

  test "renders alpha-letter icons as system-font letters" do
    html = render_watch(top_left: [
      {icon: "alpha-d", label: "Dishwasher"},
      {icon: "mdi-ALPHA-w", label: "Washer"},
      {icon: "alpha-d-circle", label: "Dryer"}
    ])

    assert_includes html, %(<span class="tf-w-icon tf-w-secondary tf-w-letter">D</span>)
    assert_includes html, %(<span class="tf-w-icon tf-w-secondary tf-w-letter">W</span>)
    assert_includes html, "mdi-alpha-d-circle"
    refute_includes html, %(mdi-alpha-d")
  end

  private

  def day_group
    {
      day_name: "Today",
      date: Date.new(2026, 12, 7),
      show_daily: true,
      daily: [
        {summary: "38° / 22°", icon_class: "weather-snowy", weather: true},
        {summary: "Trash day", icon_class: "trash-can"}
      ],
      periodic: [{summary: "Standup", icon_class: "account-group", time_html: "9–9:15a", location: "Zoom", icon_style: "transform: rotate(90deg)"}]
    }
  end

  def render_watch(**view_object)
    ApplicationController.render(
      Devices::WatchComponent.new(
        view_object: {current_time: Time.zone.local(2026, 12, 7, 9, 0, 0), configuration: {}, top_left: [], top_right: [], weather_status: [], day_groups: []}.merge(view_object)
      ),
      layout: false
    )
  end
end
