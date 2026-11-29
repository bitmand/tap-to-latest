require "./base"
require "./ui"
require "./http"
require "./github"
require "./checksums"
require "./platform"
require "./formula"

module TapToLatest
  # Downloads every release asset and checks its sha256 against the release's
  # checksums file. Nothing is written unless every asset matches.
  class Verifier
    alias Hasher = Proc(String, Http::Download)

    def initialize(
      @checksums : Checksums,
      @checksums_name : String,
      @platforms : Hash(GitHub::Asset, Platform),
      @hasher : Hasher = ->(url : String) { Http.hash_stream(url) },
    )
    end

    def verify(assets : Array(GitHub::Asset)) : Array(Bottle)
      subjects = assets.reject { |asset| asset.name == @checksums_name }
      UI.step "verifying #{subjects.size} #{subjects.size == 1 ? "asset" : "assets"}"

      bottles = [] of Bottle
      failures = [] of String

      subjects.each do |asset|
        expected = @checksums[asset.name]

        unless expected
          message = "#{asset.name} is not listed in #{@checksums_name}"
          if @platforms.has_key?(asset)
            UI.bad message
            failures << message
          else
            UI.note "skipping #{asset.name} (not in #{@checksums_name})"
          end
          next
        end

        download = @hasher.call(asset.browser_download_url)

        if download.sha256 == expected
          UI.ok "#{asset.name} #{UI.dim("(#{human_size(download.size)})")}"
          UI.note "sha256 #{download.sha256}"

          if (platform = @platforms[asset]?)
            bottles << Bottle.new(
              platform: platform,
              asset_name: asset.name,
              url: asset.browser_download_url,
              sha256: download.sha256,
              size: download.size,
            )
          end
        else
          UI.bad "#{asset.name} checksum mismatch"
          UI.note "expected #{expected}"
          UI.note "actual   #{download.sha256}"
          failures << "#{asset.name}: expected #{expected}, got #{download.sha256}"
        end
      end

      unless failures.empty?
        raise Error.new(
          "#{failures.size} of #{subjects.size} assets failed verification — formula not written:\n  " +
          failures.join("\n  ")
        )
      end

      raise Error.new("no verified platform assets to put in the formula") if bottles.empty?

      order = Platform.all
      bottles.sort_by! { |bottle| order.index(bottle.platform) || Int32::MAX }
      bottles
    end

    private def human_size(bytes : Int64) : String
      units = ["B", "KiB", "MiB", "GiB"]
      value = bytes.to_f
      index = 0
      while value >= 1024 && index < units.size - 1
        value /= 1024
        index += 1
      end
      index.zero? ? "#{bytes} B" : "#{value.round(1)} #{units[index]}"
    end
  end
end
