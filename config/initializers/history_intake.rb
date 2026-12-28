# Reject large bodies before Rack parses multipart uploads or Rails logs parameters.
# Require a known length so chunked requests cannot bypass the limit.
class HistoryIntakeLimit
  def initialize(app)
    @app = app
  end

  def call(env)
    if env["REQUEST_METHOD"] == "POST" && env["PATH_INFO"].delete_suffix("/") == "/history/contribute"
      length = env["CONTENT_LENGTH"].to_s
      if !length.match?(/\A\d+\z/) || length.to_i > 32.megabytes || env["HTTP_TRANSFER_ENCODING"].present?
        return [ 413, { "content-type" => "text/plain", "cache-control" => "no-store" },
          [ "Please choose files totaling 30 MB or less and try again." ] ]
      end
    end
    @app.call(env)
  end
end

Rails.application.config.middleware.insert_before Rails::Rack::Logger, HistoryIntakeLimit
Rails.application.config.filter_parameters += [ :contribution ]

# Keep local submissions separate from the read-only calendar client.
Rails.application.config.x.history_intake_origin = if Rails.env.production?
  "https://members.wipost165.org"
else
  ENV.fetch("HISTORY_INTAKE_ORIGIN", "https://members.wipost165.org")
end
