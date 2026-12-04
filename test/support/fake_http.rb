# frozen_string_literal: true

class FakeHttp
  class Unstubbed < StandardError
  end

  attr_reader :requests

  def initialize
    @stubs = {}
    @requests = []
  end

  def stub_get(url, status: 200, body: {}, headers: {}, params: nil)
    (stubs[[url, params]] ||= []) << build_response(status:, body:, headers:)
  end

  def stub_error(url, error)
    (stubs[[url, nil]] ||= []) << error
  end

  def get(url, headers: {}, params: {})
    requests << [url, headers, params]
    queue = stubbed_responses(url, params)
    response = queue.size > 1 ? queue.shift : queue.first
    raise response if response.is_a?(Exception)

    response
  end

  private

  attr_reader :stubs

  def stubbed_responses(url, params)
    stubs[[url, params]] || stubs[[url, nil]] || raise(Unstubbed, "No stub for GET #{url} with params #{params}")
  end

  def build_response(status:, body:, headers:)
    Providers::Http::Response.new(
      status:,
      headers: headers.transform_keys { it.to_s.downcase },
      body: body.is_a?(String) ? body : body.to_json
    )
  end
end
