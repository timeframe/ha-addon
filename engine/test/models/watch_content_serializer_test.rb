# frozen_string_literal: true

require "test_helper"

class WatchContentSerializerTest < Minitest::Test
  def now
    @now ||= Time.find_zone("America/Denver").local(2026, 1, 15, 9, 30, 42)
  end

  def event(**overrides)
    {summary: "Event", icon_class: nil, icon_text: nil, icon_style: nil, location: nil,
     time_html: "9 - 10am", start_time: "9a", starts_at: "2026-01-15T09:00:00-07:00",
     ends_at: "2026-01-15T10:00:00-07:00", weather: false, weather_ranged: false, timeframe_icon: nil}.merge(overrides)
  end

  def view(**overrides)
    {
      current_time: now,
      now_playing: {artist: "Artist", track: "Song"},
      current_temperature: "34°",
      weather_status: [{icon: "weather-windy", label: "20mph"}, {icon: "weather-windy", label: "gusts"}],
      top_left: [{icon: "lock", label: "Front"}, {icon: "lock", label: "Back"}],
      top_right: [{icon: "washing-machine", label: "", rotation: 90}],
      minutely_precipitation_bars: [3, 50, 100],
      minutely_weather_minutes_icon: "water",
      banner: {title: "Storm", description: "Snow <b>heavy</b><br>Stay home"},
      day_groups: [{
        day_name: "Today", date: now.to_date, show_daily: true,
        daily: [event(summary: "38° / 22°", weather: true, icon_class: "weather-snowy", precip: [{icon: "water", label: "40%"}], wind_gust: 30),
          event(summary: "Holiday", icon_text: "H", location: "Home")],
        periodic: [event(summary: "Standup", icon_class: "account", icon_style: "display: inline-block; transform: rotate(270deg); ")]
      }]
    }.merge(overrides)
  end

  def json(view_object = view, device: nil)
    WatchContentSerializer.new(view_object: view_object, device: device).as_json
  end

  def test_omits_all_event_locations
    locations = ["https://zoom.us/j/123", "Room 4", "www.example.com", "Home"]
    group = json(view(day_groups: [{day_name: "Today", date: now.to_date, show_daily: true, daily: [],
                                    periodic: locations.map { |location| event(location: location) }}]))[:day_groups].first

    assert_equal [nil, nil, nil, nil], group[:timed].map { |event| event[:subtitle] }
  end

  def test_serializes_mira_view_in_watch_order
    result = json

    assert_equal %i[version generated_at timezone device_name now_playing weather statuses banners day_groups], result.keys
    assert_equal 1, result[:version]
    assert_equal "2026-01-15T09:30:42-07:00", result[:generated_at]
    assert_equal "America/Denver", result[:timezone]
    assert_equal({title: "Song", artist: "Artist", icon: "volume-high"}, result[:now_playing])
  end

  def test_weather_consolidates_icons_and_normalizes_minutely_bars
    weather = json[:weather]

    assert_equal "34°", weather[:current_temperature]
    assert_equal ["weather-windy"], weather[:icons]
    assert_equal [{icon: "weather-windy", label: "20mph, gusts"}], weather[:status]
    assert_equal({summary: nil, icon: "water", start_at: "2026-01-15T09:30:00-07:00", interval_minutes: 1, values: [0.03, 0.5, 1.0]},
      weather[:minutely])
  end

  def test_weather_is_nil_without_any_weather_data
    result = json(view(current_temperature: nil, weather_status: [], minutely_precipitation_bars: nil))

    assert_nil result[:weather]
  end

  def test_weather_without_minutely
    assert_nil json(view(minutely_precipitation_bars: []))[:weather][:minutely]
  end

  def test_statuses_consolidate_labels_and_keep_rotation
    statuses = json[:statuses]

    assert_equal [{icon: "lock", label: "Front, Back"}], statuses[:top_left]
    assert_equal [{icon: "washing-machine", label: nil, rotation: 90}], statuses[:top_right]
  end

  def test_banner_is_plain_text
    assert_equal [{icon: "alert", label: "Storm", description: "Snow heavy\nStay home", style: "alert"}], json[:banners]
    assert_equal [], json(view(banner: nil))[:banners]
    assert_nil json(view(banner: {title: "Storm", description: ""}))[:banners].first[:description]
  end

  def test_now_playing_nil_when_nothing_playing
    assert_nil json(view(now_playing: nil))[:now_playing]
  end

  def test_day_group_splits_weather_all_day_and_timed
    group = json[:day_groups].first

    assert_equal "2026-01-15", group[:date]
    assert_equal "Today", group[:title]
    assert_equal({icon: "weather-snowy", high: "38°", low: "22°", summary: nil, precip: [{icon: "water", label: "40%"}], wind_gust: 30},
      group[:daily_weather])
    assert_equal [{title: "Holiday", icon: "alpha-h", subtitle: nil}], group[:all_day]
    assert_equal [{title: "Standup", icon: "account", starts_at: "2026-01-15T09:00:00-07:00",
                   ends_at: "2026-01-15T10:00:00-07:00", time_label: "9 - 10am", subtitle: nil, rotation: 270.0}], group[:timed]
  end

  def test_start_time_only_uses_start_time_label
    assert_equal "9a", json(view(start_time_only: true))[:day_groups].first[:timed].first[:time_label]
  end

  def test_unsplittable_daily_weather_keeps_summary
    groups = view[:day_groups]
    groups.first[:daily] = [event(summary: "Sunny", weather: true, icon_class: "weather-sunny")]

    weather = json(view(day_groups: groups))[:day_groups].first[:daily_weather]

    assert_nil weather[:high]
    assert_nil weather[:low]
    assert_equal "Sunny", weather[:summary]
  end

  def test_hidden_daily_section
    groups = view[:day_groups]
    groups.first[:show_daily] = false

    group = json(view(day_groups: groups))[:day_groups].first

    assert_nil group[:daily_weather]
    assert_equal [], group[:all_day]
    assert_equal 1, group[:timed].size
  end

  def test_only_show_events_with_icons_keeps_weather_and_icon_events
    groups = view[:day_groups]
    groups.first[:periodic] << event(summary: "Tagged", timeframe_icon: "star", icon_class: "star")

    group = json(view(day_groups: groups, configuration: {"only_show_events_with_icons" => "true"}))[:day_groups].first

    assert group[:daily_weather]
    assert_equal [], group[:all_day]
    assert_equal ["Tagged"], group[:timed].map { |e| e[:title] }
  end

  def test_omits_ended_timed_events
    periodic = [
      event(summary: "Ended", starts_at: "2026-01-15T08:00:00-07:00", ends_at: "2026-01-15T09:00:00-07:00"),
      event(summary: "Ends now", starts_at: "2026-01-15T09:00:00-07:00", ends_at: "2026-01-15T09:30:42-07:00"),
      event(summary: "In progress", starts_at: "2026-01-15T09:00:00-07:00", ends_at: "2026-01-15T10:00:00-07:00"),
      event(summary: "Future", starts_at: "2026-01-15T11:00:00-07:00", ends_at: "2026-01-15T12:00:00-07:00"),
      event(summary: "Started, no end", starts_at: "2026-01-15T09:00:00-07:00", ends_at: nil),
      event(summary: "Upcoming, no end", starts_at: "2026-01-15T10:00:00-07:00", ends_at: nil)
    ]
    group = json(view(day_groups: [{day_name: "Today", date: now.to_date, show_daily: false, periodic: periodic}]))[:day_groups].first

    assert_equal ["In progress", "Future", "Upcoming, no end"], group[:timed].map { |e| e[:title] }
  end

  def test_omits_past_and_empty_day_groups
    groups = [
      {day_name: "Yesterday", date: now.to_date - 1, show_daily: true, daily: [event(summary: "Old holiday")], periodic: []},
      {day_name: "Today", date: now.to_date, show_daily: true, daily: [],
       periodic: [event(summary: "Ended", ends_at: "2026-01-15T09:00:00-07:00")]},
      {day_name: "Tomorrow", date: now.to_date + 1, show_daily: true,
       daily: [event(summary: "40° / 20°", weather: true)], periodic: []},
      {day_name: "Friday", date: now.to_date + 2, show_daily: true, daily: [event(summary: "Trip")], periodic: []}
    ]

    assert_equal ["Tomorrow", "Friday"], json(view(day_groups: groups))[:day_groups].map { |g| g[:title] }
  end

  def test_device_name_and_empty_sections
    device = Device.new(name: "Wrist", model: "apple_watch")
    result = json({}, device: device)

    assert_equal "Wrist", result[:device_name]
    assert_nil result[:generated_at]
    assert_nil result[:timezone]
    assert_equal [], result[:day_groups]
    assert_equal({top_left: [], top_right: []}, result[:statuses])
  end
end
