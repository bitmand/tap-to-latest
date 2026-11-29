require "json"
require "./http"

module TapToLatest
  module GitHub
    extend self

    API = "https://api.github.com"

    struct License
      include JSON::Serializable
      property spdx_id : String?
    end

    struct Repository
      include JSON::Serializable
      property full_name : String
      property description : String?
      property homepage : String?
      property html_url : String
      property license : License?

      def spdx_license : String?
        license.try(&.spdx_id).try { |id| id unless id.empty? || id == "NOASSERTION" }
      end
    end

    struct Asset
      include JSON::Serializable
      property name : String
      property size : Int64
      property browser_download_url : String

      def initialize(@name : String, @browser_download_url : String, @size : Int64 = 0_i64)
      end
    end

    struct Release
      include JSON::Serializable
      property tag_name : String
      property name : String?
      property html_url : String
      property assets : Array(Asset)

      # "v1.2.3" -> "1.2.3", "tool-v1.2.3" -> "1.2.3"
      def version : String
        if match = tag_name.match(/v?(\d[\w.+-]*)\z/)
          match[1]
        else
          tag_name.lchop('v')
        end
      end
    end

    def repository(owner : String, repo : String) : Repository
      Repository.from_json(api_get("#{API}/repos/#{owner}/#{repo}", "repository #{owner}/#{repo}"))
    end

    def latest_release(owner : String, repo : String) : Release
      Release.from_json(api_get("#{API}/repos/#{owner}/#{repo}/releases/latest", "latest release of #{owner}/#{repo}"))
    end

    def release(owner : String, repo : String, tag : String) : Release
      Release.from_json(api_get("#{API}/repos/#{owner}/#{repo}/releases/tags/#{URI.encode_path_segment(tag)}", "release #{tag} of #{owner}/#{repo}"))
    end

    private def api_get(url : String, what : String) : String
      Http.get_string(url, "application/vnd.github+json")
    rescue ex : Error
      message = ex.message.to_s
      if message.includes?("HTTP 404")
        raise Error.new("could not find #{what} (HTTP 404) — check the name, or set GITHUB_TOKEN for a private repo")
      elsif message.includes?("HTTP 403") || message.includes?("HTTP 429")
        raise Error.new("GitHub API rate limit hit while fetching #{what} — set GITHUB_TOKEN to raise the limit")
      else
        raise Error.new("failed to fetch #{what}: #{message}")
      end
    end
  end
end
