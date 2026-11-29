require "./base"
require "./platform"

module TapToLatest
  # A verified download that will become one `url`/`sha256` pair in the formula.
  record Bottle,
    platform : Platform,
    asset_name : String,
    url : String,
    sha256 : String,
    size : Int64 do
    ARCHIVE_EXTENSIONS = [".tar.gz", ".tgz", ".tar.xz", ".txz", ".tar.bz2", ".tbz", ".tar", ".zip"]

    def archive? : Bool
      name = asset_name.downcase
      ARCHIVE_EXTENSIONS.any? { |ext| name.ends_with?(ext) }
    end
  end

  # Renders a Homebrew formula for a set of verified release assets.
  class Formula
    getter repo : String
    getter version : String
    getter bottles : Array(Bottle)

    def initialize(
      @repo : String,
      @version : String,
      @desc : String?,
      @homepage : String,
      @license : String?,
      @bottles : Array(Bottle),
    )
    end

    def self.file_name(repo : String) : String
      "#{repo.downcase}.rb"
    end

    # Mirrors Homebrew's Formulary.class_s: claude-statusline -> ClaudeStatusline.
    def self.class_name(repo : String) : String
      repo.capitalize
        .gsub(/[-_.\s]([a-zA-Z0-9])/) { |_, match| match[1].upcase }
        .tr("+", "x")
        .sub(/(.)@(\d)/) { |_, match| "#{match[1]}AT#{match[2]}" }
    end

    def render : String
      String.build do |io|
        io << "class " << Formula.class_name(@repo) << " < Formula\n"
        io << "  desc \"" << escape(description) << "\"\n"
        io << "  homepage \"" << escape(@homepage) << "\"\n"
        # Order matters: `brew style` (FormulaAudit/ComponentsOrder) wants
        # desc, homepage, version, license.
        io << "  version \"" << @version << "\"\n"
        io << "  license \"" << escape(@license.not_nil!) << "\"\n" if @license

        [Os::MacOS, Os::Linux].each do |os|
          for_os = @bottles.select { |bottle| bottle.platform.os == os }
          next if for_os.empty?

          io << "\n  " << os.homebrew_block << " do\n"
          for_os.each_with_index do |bottle, index|
            io << "\n" if index > 0
            io << "    " << bottle.platform.arch.homebrew_block << " do\n"
            io << "      url \"" << url_template(bottle) << "\"\n"
            io << "      sha256 \"" << bottle.sha256 << "\"\n"
            io << "    end\n"
          end
          io << "  end\n"
        end

        io << "\n  def install\n    " << install_line << "\n  end\n"
        io << "\n  test do\n    " << test_line << "\n  end\n"
        io << "end\n"
      end
    end

    private def description : String
      desc = @desc.try(&.strip)
      return @repo if desc.nil? || desc.empty?
      desc.sub(/\A(An?|The)\s+/i, "").rchop('.')
    end

    # Replaces the literal version in the URL with Ruby's #{version} so the
    # generated file stays readable and diffs cleanly between releases. Very
    # short versions are left alone: they could match unrelated text.
    private def url_template(bottle : Bottle) : String
      url = escape(bottle.url)
      return url if @version.size < 3
      url.gsub(@version, "\#{version}")
    end

    private def install_line : String
      if @bottles.all?(&.archive?)
        "bin.install \"#{@repo}\""
      else
        "bin.install Dir[\"#{@repo}*\"].first => \"#{@repo}\""
      end
    end

    private def test_line : String
      "assert_match version.to_s, shell_output(\"\#{bin}/#{@repo} --version\")"
    end

    private def escape(text : String) : String
      text.gsub('\\', "\\\\").gsub('"', "\\\"")
    end
  end
end
