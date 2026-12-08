# frozen_string_literal: true

# Serializes the Mira Pro view object (Device#device_content, the same pipeline
# the Mira template renders) into the v1 Apple Watch content JSON, in watch
# display order: now playing, weather, statuses, banners, day groups. The
# standalone date/clock is intentionally omitted; event times and day headings
# are kept. Icons are MDI names without the "mdi-" prefix. Only current and
# future content is included: ended timed events and past or empty day groups
# are omitted.
class WatchContentSerializer
  VERSION = 1
  NOW_PLAYING_ICON = "volume-high"
  BANNER_ICON = "alert"
  ROTATION_PATTERN = /rotate\((-?\d+(?:\.\d+)?)deg\)/

  def initialize(view_object:, device: nil)
    @view_object = view_object
    @device = device
  end

  def as_json(*)
    {
      version: VERSION,
      generated_at: current_time&.iso8601,
      timezone: timezone,
      device_name: @device&.name,
      now_playing: now_playing,
      weather: weather,
      statuses: statuses,
      banners: banners,
      day_groups: day_groups
    }
  end

  private

  def current_time
    @view_object[:current_time]
  end

  def timezone
    current_time&.time_zone&.tzinfo&.name
  end

  def configuration
    @view_object[:configuration] || {}
  end

  def now_playing
    playing = @view_object[:now_playing]
    return nil if playing.blank?

    {title: playing[:track].presence, artist: playing[:artist].presence, icon: NOW_PLAYING_ICON}
  end

  def weather
    status = consolidate(@view_object[:weather_status])
    temperature = @view_object[:current_temperature].presence
    minutely = minutely_precipitation
    return nil if temperature.nil? && status.empty? && minutely.nil?

    {
      current_temperature: temperature,
      icons: status.map { |item| item[:icon] },
      status: status,
      minutely: minutely
    }
  end

  # Mira renders 3-100px bars; the watch gets the same bars normalized to 0-1.
  def minutely_precipitation
    bars = @view_object[:minutely_precipitation_bars]
    return nil if bars.blank?

    {
      summary: nil,
      icon: @view_object[:minutely_weather_minutes_icon],
      start_at: current_time&.change(sec: 0)&.iso8601,
      interval_minutes: 1,
      values: bars.map { |bar| (bar.to_f / 100.0).clamp(0.0, 1.0) }
    }
  end

  def statuses
    {
      top_left: consolidate(@view_object[:top_left]),
      top_right: consolidate(@view_object[:top_right])
    }
  end

  # Matches the Mira layout, which merges items sharing an icon and rotation.
  def consolidate(items)
    Devices::StatusBarComponent.consolidate(Array(items)).map do |group|
      with_rotation({icon: group[:icon], label: group[:labels].join(", ").presence}, group[:rotation])
    end
  end

  def banners
    banner = @view_object[:banner]
    return [] if banner.blank?

    description = banner[:description].presence &&
      ActionController::Base.helpers.strip_tags(banner[:description].to_s.gsub(/<br\s*\/?>/i, "\n")).strip.presence
    [{icon: BANNER_ICON, label: banner[:title], description: description, style: "alert"}]
  end

  def day_groups
    Array(@view_object[:day_groups]).filter_map do |group|
      next if past_date?(group[:date])

      daily = group[:show_daily] ? filter_icons(group[:daily]) : []
      weather_event, all_day = daily.partition { |event| event[:weather] }
      timed = filter_icons(group[:periodic]).reject { |event| ended?(event) }
      next if weather_event.empty? && all_day.empty? && timed.empty?

      {
        date: group[:date]&.iso8601,
        title: group[:day_name],
        daily_weather: daily_weather(weather_event.first),
        all_day: all_day.map { |event| all_day_event(event) },
        timed: timed.map { |event| timed_event(event) }
      }
    end
  end

  def past_date?(date)
    date && current_time && date.to_date < current_time.to_date
  end

  # In-progress events are current; events without an end are past once started.
  def ended?(event)
    return false unless current_time

    ends_at = parse_time(event[:ends_at].presence)
    return ends_at <= current_time if ends_at

    starts_at = parse_time(event[:starts_at].presence)
    starts_at.present? && starts_at < current_time
  end

  def parse_time(value)
    value.is_a?(String) ? Time.iso8601(value) : value
  end

  # Mira's "only show events with icons" option hides calendar events without an
  # icon but always keeps weather and alerts.
  def filter_icons(events)
    events = Array(events)
    return events unless configuration["only_show_events_with_icons"] == "true"

    events.select { |event| event[:timeframe_icon] || event[:weather] || event[:weather_ranged] }
  end

  # Daily weather summaries are formatted "high° / low°" by the weather APIs.
  def daily_weather(event)
    return nil unless event

    high, low = event[:summary].to_s.split(" / ", 2)
    split = high.present? && low.present?
    {
      icon: icon_for(event),
      high: split ? high : nil,
      low: split ? low : nil,
      summary: split ? nil : event[:summary],
      precip: Array(event[:precip]).map { |part| {icon: part[:icon], label: part[:label]} },
      wind_gust: event[:wind_gust]
    }
  end

  def all_day_event(event)
    with_rotation({title: event[:summary], icon: icon_for(event), subtitle: nil}, rotation_for(event))
  end

  def timed_event(event)
    time_label = @view_object[:start_time_only] ? event[:start_time] : event[:time_html]
    with_rotation(
      {
        title: event[:summary],
        icon: icon_for(event),
        starts_at: event[:starts_at],
        ends_at: event[:ends_at],
        time_label: time_label.presence,
        subtitle: nil
      },
      rotation_for(event)
    )
  end

  # Mira renders "alpha-x" icons as a text letter; MDI ships matching
  # "alpha-x" glyphs, so the watch gets the icon name back.
  def icon_for(event)
    return "alpha-#{event[:icon_text].downcase}" if event[:icon_text].present?

    event[:icon_class].presence
  end

  def rotation_for(event)
    match = event[:icon_style].to_s.match(ROTATION_PATTERN)
    match && match[1].to_f
  end

  def with_rotation(hash, rotation)
    rotation.nil? ? hash : hash.merge(rotation: rotation)
  end
end
