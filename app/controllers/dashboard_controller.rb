class DashboardController < ApplicationController
  def index
    @settings = Weatherbox::Settings.load
  end
end
