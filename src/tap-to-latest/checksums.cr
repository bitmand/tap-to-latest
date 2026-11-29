require "./base"
require "./github"

module TapToLatest
  # A parsed `sha256sum`-style file: "<hex>  <filename>" per line.
  class Checksums
    SHA256_HEX = /\A[0-9a-f]{64}\z/

    getter entries : Hash(String, String)

    def initialize(@entries : Hash(String, String))
    end

    def self.parse(content : String, source : String) : Checksums
      entries = {} of String => String

      content.each_line.with_index(1) do |line, number|
        line = line.strip
        next if line.empty? || line.starts_with?('#')

        parts = line.split(/\s+/, 2)
        raise Error.new("#{source}:#{number}: cannot parse checksum line: #{line.inspect}") unless parts.size == 2

        hash = parts[0].downcase
        # `sha256sum -b` marks binary mode with a leading '*'.
        name = File.basename(parts[1].lstrip.lchop('*'))

        unless hash.matches?(SHA256_HEX)
          raise Error.new("#{source}:#{number}: #{hash.inspect} is not a sha256 digest")
        end

        entries[name] = hash
      end

      raise Error.new("#{source} contains no checksums") if entries.empty?

      new(entries)
    end

    def [](name : String) : String?
      @entries[name]?
    end

    def size : Int32
      @entries.size
    end

    # Detects the checksums asset among a release's assets.
    def self.find_asset(assets : Array(GitHub::Asset)) : GitHub::Asset?
      assets.find { |asset| checksums_name?(asset.name) }
    end

    CHECKSUMS_FILE = /\A(sha-?256sums?|shasums?|checksums?(-sha-?256)?)(\.txt)?\z/

    def self.checksums_name?(name : String) : Bool
      name.downcase.matches?(CHECKSUMS_FILE)
    end
  end
end
