# frozen_string_literal: true

module Api
  # JSON API for the watch-only Apple Watch app (v1 contract).
  #
  #   POST /api/watch/pairing  -> start pairing, returns a code + secret pairing token
  #   GET  /api/watch/pairing  -> poll with "Authorization: Bearer <pairing_token>"
  #   GET  /api/watch/content  -> content with "Authorization: Bearer <device_token>"
  #
  # Routes are defined per app; only the cloud app (timeframe.app) routes these.
  class WatchController < ActionController::API
    include ActionController::HttpAuthentication::Token::ControllerMethods

    POLL_INTERVAL_SECONDS = 5

    # Where a signed-in user enters the watch's pairing code. Defaults to the
    # dashboard, whose Add Device form claims pending devices by code; host
    # apps can override it (e.g. in an initializer).
    class_attribute :pair_path, default: "/"

    rate_limit to: 10, within: 1.minute, only: :create

    def create
      pending = PendingDevice.create_for_watch!

      render status: :created, json: {
        pairing_code: pending.pairing_code,
        pairing_token: pending.pairing_token,
        expires_at: pending.expires_at.iso8601,
        pair_url: "#{request.base_url}#{pair_path}",
        poll_interval_seconds: POLL_INTERVAL_SECONDS
      }
    end

    def pairing
      pending = PendingDevice.find_by_pairing_token(bearer_token)
      return render(status: :gone, json: {status: "expired"}) unless pending&.watch?

      if pending.claimed_device&.watch?
        device = pending.claimed_device
        render json: {
          status: "paired",
          device_token: pending.exchange_watch_token!,
          device_id: device.id,
          device_name: device.name,
          timezone: device.location&.time_zone
        }
      elsif pending.expired?
        pending.destroy
        render status: :gone, json: {status: "expired"}
      else
        pending.keep_alive!
        render status: :accepted, json: {status: "pending", expires_at: pending.expires_at.iso8601}
      end
    end

    def content
      device = Device.authenticate_watch_token(bearer_token)
      return head(:unauthorized) unless device

      device.update_column(:last_connection_at, Time.current)

      view_object = device.device_content
      view_object[:configuration] = device.configuration || {}
      payload = WatchContentSerializer.new(view_object: view_object, device: device).as_json

      etag = Digest::SHA256.hexdigest(payload.except(:generated_at).to_json)
      render json: payload if stale?(etag: etag, public: false)
    end

    private

    def bearer_token
      return @bearer_token if defined?(@bearer_token)

      @bearer_token = ActionController::HttpAuthentication::Token.token_and_options(request)&.first
    end
  end
end
