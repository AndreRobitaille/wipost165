require "net/http"
require "timeout"

# Write-only handoff. Never use the site's read-only publishing token here.
class HistoryIntake
  class Unavailable < StandardError; end
  class Conflict < StandardError; end
  class Busy < StandardError; end
  class Invalid < StandardError; end

  PATH = "/history_submissions/intake".freeze
  REFERENCE = /\AH-[0-9A-F]{12}\z/

  def initialize(origin: Rails.configuration.x.history_intake_origin,
    token: ENV["HISTORY_INTAKE_TOKEN"].presence || Rails.application.credentials[:history_intake_token])
    @origin = URI.parse(origin)
    @token = token.to_s
    loopback = !Rails.env.production? && @origin.scheme == "http" && @origin.host == "127.0.0.1"
    unless (loopback || @origin.is_a?(URI::HTTPS)) && @origin.host.present? && !@origin.userinfo &&
        !@origin.query && !@origin.fragment && [ "", "/" ].include?(@origin.path)
      raise ArgumentError, "History intake requires a trusted HTTPS origin"
    end
  end

  def submit(contribution)
    status, result = send_form(contribution, validation: false)
    case status
    when 200, 201
      reference = result["reference"]
      return reference if reference.is_a?(String) && reference.match?(REFERENCE)
    when 409 then raise Conflict
    when 422 then raise Invalid
    when 429 then raise Busy
    end
    raise Unavailable
  end

  # Operator-only check for the production connection. Public requests cannot
  # select this mode. It exercises authentication, parsing and file validation.
  def verify!(contribution)
    status, result = send_form(contribution, validation: true)
    raise Unavailable unless status == 200 && result == { "valid" => true }
    true
  end

  private

  def send_form(contribution, validation:)
    raise Invalid unless contribution.valid?
    raise Unavailable if @token.blank? || @token.match?(/[[:space:]]/)

    request = Net::HTTP::Post.new(PATH, "Accept" => "application/json", "Authorization" => "Bearer #{@token}")
    request["History-Validation-Only"] = "1" if validation
    parts = [ [ "payload", JSON.generate(contribution.payload) ] ]
    contribution.files.each do |file|
      file.rewind
      parts << [ "files[]", file.tempfile, { filename: file.original_filename, content_type: file.content_type } ]
    end
    # Net::HTTP spools multipart data to a tempfile and supplies Content-Length.
    request.set_form(parts, "multipart/form-data")
    http = Net::HTTP.new(@origin.host, @origin.port, nil)
    http.use_ssl = @origin.scheme == "https"
    http.open_timeout = 3
    http.write_timeout = 15
    http.read_timeout = 12
    http.max_retries = 0
    Timeout.timeout(25) do
      http.start do
        http.request(request) do |response|
          body = +"".b
          response.read_body do |chunk|
            body << chunk
            raise Unavailable if body.bytesize > 4.kilobytes
          end
          status = response.code.to_i
          return [ status, {} ] unless status.in?([ 200, 201 ])

          raise Unavailable unless response.content_type == "application/json"
          result = JSON.parse(body, max_nesting: 3, allow_duplicate_key: false)
          raise Unavailable unless result.is_a?(Hash)
          return [ status, result ]
        end
      end
    end
  rescue Timeout::Error, SocketError, SystemCallError, IOError, OpenSSL::SSL::SSLError,
    Net::HTTPBadResponse, Net::ProtocolError, JSON::ParserError, EncodingError
    # Transport failures can contain headers, filenames or parts of a response.
    raise Unavailable, "History delivery could not be confirmed", cause: nil
  end
end
