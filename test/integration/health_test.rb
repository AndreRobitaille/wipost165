require "test_helper"

class HealthTest < ActionDispatch::IntegrationTest
  test "the public app has no database, upload, or job railtie and exposes only read routes" do
    loaded_railties = Rails.application.railties.map { |railtie| railtie.class.name }
    assert_empty loaded_railties & %w[ActiveRecord::Railtie ActiveStorage::Engine ActiveJob::Railtie]

    mutating_routes = Rails.application.routes.routes.reject { |route| %w[GET HEAD].include?(route.verb) }
    assert_empty mutating_routes.map { |route| [ route.verb, route.path.spec.to_s ] }
  end

  test "the application boots and responds to health checks" do
    get rails_health_check_url

    assert_response :success
    assert_equal "text/html", response.media_type
  end
end
