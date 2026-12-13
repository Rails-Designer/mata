require_relative "test_helper"
require "rack/body_proxy"

class TestAgent < Minitest::Test
  include Rack::Test::Methods
  include TestHelpers

  def setup
    @agent = Mata::Agent.new
  end

  def test_inserts_script_into_html
    html = "<html><head></head><body>Content</body></html>"
    status, _, body = @agent.insert(200, {"Content-Type" => "text/html"}, [html])

    assert_equal 200, status
    assert_includes body.first, '<script src="/__mata/client.js"></script>'
    assert_includes body.first, "</head>"
  end

  def test_injects_data_attributes_when_retry_is_set
    agent = Mata::Agent.new(retry: 5000)
    html = "<html><head></head><body>Content</body></html>"
    _, _, body = agent.insert(200, {"Content-Type" => "text/html"}, [html])

    assert_includes body.first, 'data-mata-retry="5000"'
  end

  def test_injects_data_attribute_when_log_level_is_set
    agent = Mata::Agent.new(log_level: :silent)
    html = "<html><head></head><body>Content</body></html>"
    _, _, body = agent.insert(200, {"Content-Type" => "text/html"}, [html])

    assert_includes body.first, 'data-mata-log-level="silent"'
  end

  def test_does_not_inject_log_level_attribute_by_default
    html = "<html><head></head><body>Content</body></html>"
    _, _, body = @agent.insert(200, {"Content-Type" => "text/html"}, [html])

    refute_includes body.first, "data-mata-log-level"
  end

  def test_skips_non_html_responses
    json = '{"data": "value"}'
    _, _, body = @agent.insert(200, {"Content-Type" => "application/json"}, [json])

    assert_equal [json], body
  end

  def test_skips_html_without_head_tag
    html = "<div>No head tag</div>"
    _, _, body = @agent.insert(200, {"Content-Type" => "text/html"}, [html])

    assert_equal [html], body
  end

  def test_updates_content_length_header
    html = "<html><head></head><body></body></html>"

    _, headers, _ = @agent.insert(200, {"Content-Type" => "text/html", "Content-Length" => "39"}, [html])
    refute_equal "39", headers["Content-Length"]

    assert headers["Content-Length"].to_i > 39
  end

  def test_updates_lowercase_content_length_header
    html = "<html><head></head><body></body></html>"

    _, headers, body = @agent.insert(200, {"content-type" => "text/html", "content-length" => "39"}, [html])

    assert_equal body.first.bytesize.to_s, headers["content-length"]
    refute headers.key?("Content-Length")
  end

  def test_closes_the_original_body
    closed = []
    html = Rack::BodyProxy.new(["<html><head></head><body></body></html>"]) { closed << :html }
    json = Rack::BodyProxy.new(['{"data": "value"}']) { closed << :json }

    @agent.insert(200, {"content-type" => "text/html"}, html)
    @agent.insert(200, {"content-type" => "application/json"}, json)

    assert_equal [:html], closed
  end

  def test_passes_streaming_body_through
    streaming = ->(stream) do
      stream.write("<html><head></head></html>")
      stream.close
    end

    _, _, body = @agent.insert(200, {"content-type" => "text/html"}, streaming)

    assert_same streaming, body
  end

  def test_handles_chunked_body
    html = ["<html><head>", "</head><body></body></html>"]
    _, _, body = @agent.insert(200, {"Content-Type" => "text/html"}, html)

    assert_includes body.first, '<script src="/__mata/client.js"></script>'
  end
end
