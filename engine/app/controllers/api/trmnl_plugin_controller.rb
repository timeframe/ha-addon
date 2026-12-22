# frozen_string_literal: true

module Api
  # Content for the Timeframe Pro TRMNL plugin, which TRMNL polls with
  # "Authorization: Bearer <token>" (the token shown on the device's settings
  # page). Answers the same v1 content JSON as the Apple Watch app.
  #
  # Routes are defined per app; only the cloud app (timeframe.app) routes this.
  class TrmnlPluginController < ActionController::API
    include ActionController::HttpAuthentication::Token::ControllerMethods

    def content
      device = Device.authenticate_trmnl_plugin_token(bearer_token)
      return render(status: :unauthorized, json: {error: "Invalid Timeframe token"}) unless device

      device.update_column(:last_connection_at, Time.current)
      render json: content_payload(device)
    end

    private

    def content_payload(device)
      view_object = device.device_content
      view_object[:configuration] = device.configuration || {}
      WatchContentSerializer.new(view_object: view_object, device: device).as_json
    end

    def bearer_token
      ActionController::HttpAuthentication::Token.token_and_options(request)&.first
    end
  end
end
