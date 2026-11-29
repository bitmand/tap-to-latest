require "option_parser"
require "./base"
require "./ui"
require "./http"
require "./github"
require "./checksums"
require "./platform"
require "./formula"
require "./verifier"

module TapToLatest
  class CLI
    DEFAULT_OWNER = "bitmand"

    class Options
      property repo : String = ""
      property owner : String? = nil
      property tag : String? = nil
      property dir : String = "."
      property dry_run : Bool = false
    end

    def self.run(argv : Array(String)) : Int32
      UI.setup
      new.run(argv)
    end

    def run(argv : Array(String)) : Int32
      options = parse(argv)
      generate(options)
      0
    rescue ex : Error
      UI.error(ex.message || "unknown error")
      1
    end

    private def parse(argv : Array(String)) : Options
      options = Options.new

      parser = OptionParser.new do |p|
        p.banner = <<-BANNER
          tap-to-latest — generate a Homebrew formula from a GitHub release

          Usage: tap-to-latest [options] <repo>

            <repo>  repository name (e.g. claude-statusline or claude-statusline.rb),
                    owner/repo, or a GitHub URL

          Options:
          BANNER

        p.on("-o OWNER", "--owner=OWNER", "GitHub owner (default: $TAP_TO_LATEST_OWNER or #{DEFAULT_OWNER})") do |owner|
          options.owner = owner
        end
        p.on("-t TAG", "--tag=TAG", "Use this release tag instead of the latest release") do |tag|
          options.tag = tag
        end
        p.on("-d DIR", "--dir=DIR", "Directory to write the formula into (default: .)") do |dir|
          options.dir = dir
        end
        p.on("-n", "--dry-run", "Print the formula to stdout instead of writing it") do
          options.dry_run = true
        end
        p.on("--no-color", "Disable colored output") do
          Colorize.enabled = false
        end
        p.on("-h", "--help", "Show this help") do
          puts p
          exit 0
        end
        p.on("-V", "--version", "Show version") do
          puts "tap-to-latest #{VERSION}"
          exit 0
        end
        p.unknown_args do |args|
          if (flag = args.find(&.starts_with?('-')))
            raise Error.new("unknown option #{flag} (try --help)")
          end

          case args.size
          when 0 then raise Error.new("missing <repo> argument (try --help)")
          when 1 then options.repo = args[0]
          else        raise Error.new("expected one <repo> argument, got #{args.size}: #{args.join(", ")}")
          end
        end
        p.invalid_option do |flag|
          raise Error.new("unknown option #{flag} (try --help)")
        end
        p.missing_option do |flag|
          raise Error.new("option #{flag} needs a value (try --help)")
        end
      end

      parser.parse(argv)
      options
    end

    private def generate(options : Options) : Nil
      owner, repo = split_repo(options)

      UI.step "#{owner}/#{repo}"

      repository = GitHub.repository(owner, repo)
      release = if (tag = options.tag)
                  GitHub.release(owner, repo, tag)
                else
                  GitHub.latest_release(owner, repo)
                end

      version = release.version
      raise Error.new("release #{release.tag_name} has no version number in its tag") if version.empty?
      UI.ok "release #{UI.highlight(release.tag_name)} (version #{version})"
      UI.note release.html_url

      raise Error.new("release #{release.tag_name} has no assets") if release.assets.empty?

      checksums_asset = Checksums.find_asset(release.assets)
      unless checksums_asset
        raise Error.new(
          "release #{release.tag_name} has no checksums asset " \
          "(expected something like SHA256SUMS.txt); found: #{release.assets.map(&.name).join(", ")}"
        )
      end

      UI.step "checksums"
      content = Http.get_string(checksums_asset.browser_download_url)
      checksums = Checksums.parse(content, checksums_asset.name)
      UI.ok "#{checksums_asset.name} — #{checksums.size} #{checksums.size == 1 ? "entry" : "entries"}"

      selected = select_assets(release)
      raise Error.new("no platform assets found in release #{release.tag_name}; assets: #{release.assets.map(&.name).join(", ")}") if selected.empty?

      verifier = Verifier.new(checksums, checksums_asset.name, selected.invert)
      bottles = verifier.verify(release.assets)

      formula = Formula.new(
        repo: repo,
        version: version,
        desc: repository.description,
        homepage: homepage_for(repository),
        license: repository.spdx_license,
        bottles: bottles,
      )

      write(formula, repo, options)
    end

    private def split_repo(options : Options) : {String, String}
      input = options.repo.strip.chomp('/')
      raise Error.new("missing <repo> argument (try --help)") if input.empty?

      # A formula file names its repo, so tab-completing one inside a tap works:
      # claude-statusline.rb -> claude-statusline.
      input = input.sub(/\.rb\z/i, "")

      # Accept a full URL, owner/repo, or a bare name.
      input = input.sub(%r{\Ahttps?://(www\.)?github\.com/}, "").chomp(".git")
      parts = input.split('/').reject(&.empty?)

      case parts.size
      when 1
        owner = options.owner || ENV["TAP_TO_LATEST_OWNER"]? || DEFAULT_OWNER
        {owner, parts[0]}
      when 2
        if (owner = options.owner) && owner != parts[0]
          raise Error.new("conflicting owners: --owner #{owner} vs #{parts[0]} in #{options.repo}")
        end
        {parts[0], parts[1]}
      else
        raise Error.new("cannot read #{options.repo.inspect} as a repository name, owner/repo, or GitHub URL")
      end
    end

    private def homepage_for(repository : GitHub::Repository) : String
      if (homepage = repository.homepage) && !homepage.strip.empty?
        homepage.strip
      else
        repository.html_url
      end
    end

    # One asset per platform slot, preferring archives and non-musl builds.
    private def select_assets(release : GitHub::Release) : Hash(Platform, GitHub::Asset)
      candidates = {} of Platform => Array(GitHub::Asset)

      release.assets.each do |asset|
        next if Checksums.checksums_name?(asset.name)
        next if ignored_asset?(asset.name)
        next unless platform = Platform.from_asset_name(asset.name)
        (candidates[platform] ||= [] of GitHub::Asset) << asset
      end

      selected = {} of Platform => GitHub::Asset

      Platform.all.each do |platform|
        assets = candidates.delete(platform)
        next unless assets
        ranked = assets.sort_by { |asset| {asset_rank(asset.name), asset.name.size, asset.name} }
        selected[platform] = ranked.first
        ranked[1..].each do |skipped|
          UI.note "ignoring #{skipped.name} (already have #{ranked.first.name} for #{platform})"
        end
      end

      # Platforms Homebrew cannot express (e.g. linux-riscv64) never reach here,
      # but any leftover slot would be a bug worth surfacing.
      candidates.each_key { |platform| UI.note "ignoring unsupported platform #{platform}" }

      selected
    end

    private def ignored_asset?(name : String) : Bool
      name.downcase.matches?(/\.(asc|sig|sigstore|pem|sbom|spdx\.json|json|txt|md|deb|rpm|pkg|dmg|msi|exe)\z/)
    end

    private def asset_rank(name : String) : Int32
      name = name.downcase
      rank = Bottle::ARCHIVE_EXTENSIONS.any? { |ext| name.ends_with?(ext) } ? 0 : 1
      rank += 2 if name.includes?("musl")
      rank += 4 if name.includes?("static")
      rank
    end

    private def write(formula : Formula, repo : String, options : Options) : Nil
      content = formula.render

      if options.dry_run
        print content
        UI.step "dry run — nothing written"
        return
      end

      dir = options.dir
      raise Error.new("#{dir} is not a directory") unless Dir.exists?(dir)

      path = File.join(dir, Formula.file_name(repo))
      existed = File.exists?(path)

      if existed && File.read(path) == content
        UI.step "#{path} is already up to date"
        return
      end

      File.write(path, content)
      UI.step "#{existed ? "updated" : "created"} #{path}"
      formula_summary(formula)
    end

    private def formula_summary(formula : Formula) : Nil
      formula.bottles.each do |bottle|
        UI.item "#{bottle.platform} → #{bottle.asset_name}"
      end
    end
  end
end
