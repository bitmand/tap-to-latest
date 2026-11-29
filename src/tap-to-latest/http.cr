require "http/client"
require "uri"
require "digest/sha256"
require "./base"

module TapToLatest
  # Minimal HTTP helper: Crystal's `HTTP::Client` does not follow redirects, and
  # GitHub release downloads always redirect to object storage.
  module Http
    extend self

    MAX_REDIRECTS = 10

    record Download, sha256 : String, size : Int64

    def get_string(url : String, accept : String? = nil) : String
      current = url

      MAX_REDIRECTS.times do
        response = HTTP::Client.get(current, headers: headers(accept))

        if (location = redirect_target(response))
          current = resolve(current, location)
          next
        end

        ensure_success!(response, current)
        return response.body
      end

      raise Error.new("too many redirects while fetching #{url}")
    end

    # Streams the URL and returns its SHA256 and size without ever writing the
    # (untrusted) bytes to disk.
    def hash_stream(url : String) : Download
      current = url

      MAX_REDIRECTS.times do
        location = nil.as(String?)
        result = nil.as(Download?)

        HTTP::Client.get(current, headers: headers("application/octet-stream")) do |response|
          if (target = redirect_target(response))
            location = target
            next
          end

          ensure_success!(response, current)

          digest = Digest::SHA256.new
          counter = CountingIO.new(response.body_io)
          digest.update(counter)
          result = Download.new(sha256: digest.hexfinal, size: counter.bytes_read)
        end

        if (target = location)
          current = resolve(current, target)
          next
        end

        return result.not_nil!
      end

      raise Error.new("too many redirects while downloading #{url}")
    end

    private def headers(accept : String?) : HTTP::Headers
      headers = HTTP::Headers{"User-Agent" => "tap-to-latest/#{VERSION}"}
      headers["Accept"] = accept if accept
      if (token = ENV["GITHUB_TOKEN"]? || ENV["GH_TOKEN"]?) && !token.empty?
        headers["Authorization"] = "Bearer #{token}"
      end
      headers
    end

    private def redirect_target(response : HTTP::Client::Response) : String?
      return nil unless response.status.redirection?
      response.headers["Location"]?
    end

    private def resolve(base : String, location : String) : String
      URI.parse(base).resolve(location).to_s
    end

    private def ensure_success!(response : HTTP::Client::Response, url : String) : Nil
      return if response.success?
      raise Error.new("GET #{url} failed with HTTP #{response.status_code} #{response.status.description}")
    end

    # Wraps an IO to count how many bytes were read through it.
    class CountingIO < IO
      getter bytes_read : Int64 = 0_i64

      def initialize(@io : IO)
      end

      def read(slice : Bytes) : Int32
        read = @io.read(slice)
        @bytes_read += read
        read
      end

      def write(slice : Bytes) : Nil
        raise IO::Error.new("read-only")
      end
    end
  end
end
