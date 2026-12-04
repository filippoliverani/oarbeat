# frozen_string_literal: true

require 'net/http'

module Providers
  module Http
    OPEN_TIMEOUT = 5
    READ_TIMEOUT = 20
    NETWORK_ERRORS = [Timeout::Error, SocketError, SystemCallError, IOError, OpenSSL::SSL::SSLError].freeze

    class Error < StandardError
    end

    Response = Data.define(:status, :headers, :body) do
      def json = JSON.parse(body)

      def success? = (200..299).cover?(status)
    end

    def self.get(url, headers: {}, params: {})
      uri = build_uri(url, params)
      response = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == 'https',
                                                     open_timeout: OPEN_TIMEOUT, read_timeout: READ_TIMEOUT) do |http|
        http.get(uri.request_uri, headers)
      end
      Response.new(status: response.code.to_i, headers: response.each_header.to_h, body: response.body)
    rescue URI::InvalidURIError, *NETWORK_ERRORS => e
      raise Error, "#{e.class}: #{e.message}"
    end

    def self.build_uri(url, params)
      URI(url).tap { |uri| uri.query = URI.encode_www_form(params) if params.any? }
    end
    private_class_method :build_uri
  end
end
