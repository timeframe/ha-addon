# frozen_string_literal: true

# HTML preview of the Apple Watch app. It renders the same v1 payload the watch
# receives (WatchContentSerializer) in the watch UI's order and style, sized for
# an Apple Watch Ultra screen (422x514 px, i.e. 211x257 pt at 2x).
class Devices::WatchComponent < ViewComponent::Base
  def initialize(view_object:)
    @content = WatchContentSerializer.new(view_object: view_object).as_json
  end

  ALPHA_ICON = /\A(?:mdi-)?alpha-([a-z])\z/i

  private

  # Mirrors the watch app: `alpha-<letter>` icons render as a system-font letter.
  def icon_tag(icon, classes = nil, rotation: nil)
    style = "transform: rotate(#{rotation}deg);" if rotation
    if (letter = icon.to_s[ALPHA_ICON, 1])
      tag.span(letter.upcase, class: [classes, "tf-w-letter"].compact.join(" "), style: style)
    else
      tag.i(class: [classes, "mdi", "mdi-#{icon}"].compact.join(" "), style: style)
    end
  end

  def now_playing
    playing = @content[:now_playing]
    playing if playing && (playing[:title].present? || playing[:artist].present?)
  end

  def weather
    @content[:weather]
  end

  def minutely_values
    Array(weather&.dig(:minutely, :values))
  end

  def statuses
    (@content[:statuses][:top_left] + @content[:statuses][:top_right]).select { |item| item[:icon].present? || item[:label].present? }
  end

  def banners
    @content[:banners]
  end

  def day_groups
    @content[:day_groups].reject { |group| group[:daily_weather].nil? && group[:all_day].empty? && group[:timed].empty? }
  end

  def daily_weather_label(weather)
    [weather[:summary], weather[:high], weather[:low]].compact_blank.join(" · ")
  end

  def bar_height(value)
    [(value * 64).round, 4].max
  end

  def empty?
    now_playing.nil? && weather.nil? && statuses.empty? && banners.empty? && day_groups.empty?
  end
end
