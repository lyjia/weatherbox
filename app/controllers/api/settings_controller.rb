module Api
  class SettingsController < BaseController
    wrap_parameters false

    def show
      render json: Weatherbox::Settings.load
    end

    def update
      updated = Weatherbox::Settings.update(settings_params)
      render json: updated
    end

    private

    def settings_params
      # Allow any nested structure from settings updates
      params.permit!.to_h.deep_symbolize_keys.except(:controller, :action, :format)
    end
  end
end
