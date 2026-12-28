require "test_helper"
require "minitest/mock"
require "support/history_examples"
require "socket"

class HistoryIntakeTest < ActiveSupport::TestCase
  include HistoryExamples

  test "the write-only contract uses its own credentials, multipart payload and stable retry key" do
    details = example_details("identify").merge("attachments" => { "1" => example_attachment(example_upload) })
    submission = HistoryContribution.new(details)
    [ 201, 200 ].each do |status|
      with_response(status, '{"reference":"H-00000000ABCD"}') do |client, requests|
        assert_equal "H-00000000ABCD", client.submit(submission)
        headers, body = requests.pop
        assert_includes headers, "POST /history_submissions/intake HTTP/1.1"
        assert_includes headers, "Authorization: Bearer synthetic-test-token"
        assert_not_includes headers, "History-Validation-Only"
        assert_not_includes headers, "Cookie:"
        assert_includes headers, "Content-Type: multipart/form-data;"
        assert_includes headers, "Content-Length: #{body.bytesize}"
        payload = JSON.parse(body.split("\r\n\r\n", 2).last.split("\r\n", 2).first)
        assert_equal submission.payload, payload
        assert_includes body, 'name="files[]"; filename="band.webp"'
        assert_includes body, "Content-Type: image/webp"
        assert_includes body, File.binread(submission.files.first.path)
      end
    end
  end

  test "only the operator check asks for validation without saving" do
    with_response(200, '{"valid":true}') do |client, requests|
      assert client.verify!(HistoryContribution.new(example_details))
      assert_includes requests.pop.first, "History-Validation-Only: 1"
    end
    with_response(200, '{"reference":"H-00000000ABCD"}') do |client, _|
      assert_raises(HistoryIntake::Unavailable) { client.verify!(HistoryContribution.new(example_details)) }
    end
  end

  test "the release check uses a reserved address and a validation-only attachment" do
    with_response(200, '{"valid":true}') do |client, requests|
      HistoryIntake.stub(:new, client) do
        output, = capture_io { load Rails.root.join("script/verify_history_intake.rb") }
        assert_includes output, "Members accepted validation only"
      end
      headers, body = requests.pop
      assert_includes headers, "History-Validation-Only: 1"
      assert_includes body, "history-check@example.invalid"
      assert_includes body, 'name="files[]"; filename="sample.webp"'
    end
  end

  test "redirects, transient failures, bad references and malformed replies cannot produce a receipt" do
    [ [ 200, "{}" ], [ 201, "invalid" ], [ 200, '{"reference":"unexpected"}' ], [ 200, "[]" ],
      [ 200, " " * 4097 ], [ 200, '{"reference":"H-00000000ABCD"}', "text/html" ],
      [ 302, "" ], [ 401, "" ], [ 403, "" ], [ 503, "" ] ].each do |status, body, type|
      with_response(status, body, type || "application/json") do |client, _|
        assert_raises(HistoryIntake::Unavailable) { client.submit(HistoryContribution.new(example_details)) }
      end
    end
    { 409 => HistoryIntake::Conflict, 422 => HistoryIntake::Invalid, 429 => HistoryIntake::Busy }.each do |status, error|
      with_response(status, "private server response") do |client, _|
        assert_raises(error) { client.submit(HistoryContribution.new(example_details)) }
      end
    end
  end

  test "never send a blank credential, invalid record or untrusted origin" do
    [ "http://members.example", "https://user@members.example", "https://example.org/other", "https://example.org?q=x" ].each do |origin|
      assert_raises(ArgumentError) { HistoryIntake.new(origin:, token: "synthetic") }
    end
    client = HistoryIntake.new(token: "")
    assert_raises(HistoryIntake::Unavailable) { client.submit(HistoryContribution.new(example_details)) }
    assert_raises(HistoryIntake::Invalid) { client.submit(HistoryContribution.new({})) }
  end

  private

  def with_response(status, body, type = "application/json")
    server = TCPServer.new("127.0.0.1", 0)
    requests = Queue.new
    worker = Thread.new do
      socket = server.accept
      headers = +""
      while (line = socket.gets) && line != "\r\n"
        headers << line
      end
      requests << [ headers, socket.read(headers[/Content-Length: (\d+)/i, 1].to_i) ]
      socket.write("HTTP/1.1 #{status} Reply\r\nContent-Type: #{type}\r\nContent-Length: #{body.bytesize}\r\nConnection: close\r\n\r\n#{body}")
    ensure
      socket&.close
    end
    yield HistoryIntake.new(origin: "http://127.0.0.1:#{server.addr[1]}", token: "synthetic-test-token"), requests
  ensure
    worker&.kill
    worker&.join
    server&.close
  end
end
