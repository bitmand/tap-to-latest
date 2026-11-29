require "./spec_helper"

include TapToLatest

private DARWIN_ARM = "tool-v1.0.0-darwin-arm64.tar.gz"
private LINUX_X64  = "tool-v1.0.0-linux-x86_64.tar.gz"

private def asset(name : String)
  GitHub::Asset.new(name, "https://example.invalid/#{name}", 10_i64)
end

# Hashes an asset to the sha256 the stub was given for its URL.
private def hasher(hashes : Hash(String, String))
  ->(url : String) { Http::Download.new(sha256: hashes[url], size: 10_i64) }
end

private def verifier(
  sums : Hash(String, String),
  assets : Array(GitHub::Asset),
  hashes : Hash(String, String),
)
  platforms = {} of GitHub::Asset => Platform
  assets.each do |a|
    if platform = Platform.from_asset_name(a.name)
      platforms[a] = platform
    end
  end

  Verifier.new(Checksums.new(sums), "SHA256SUMS.txt", platforms, hasher(hashes))
end

describe TapToLatest::Verifier do
  it "returns one bottle per platform asset when every checksum matches" do
    assets = [asset(DARWIN_ARM), asset(LINUX_X64), asset("SHA256SUMS.txt")]
    sums = {DARWIN_ARM => "a" * 64, LINUX_X64 => "b" * 64}
    hashes = {
      "https://example.invalid/#{DARWIN_ARM}" => "a" * 64,
      "https://example.invalid/#{LINUX_X64}"  => "b" * 64,
    }

    bottles = verifier(sums, assets, hashes).verify(assets)

    bottles.map(&.platform).should eq [
      Platform.new(Os::MacOS, Arch::Arm64),
      Platform.new(Os::Linux, Arch::X86_64),
    ]
    bottles.map(&.sha256).should eq ["a" * 64, "b" * 64]
  end

  it "fails when one checksum does not match" do
    assets = [asset(DARWIN_ARM), asset(LINUX_X64)]
    sums = {DARWIN_ARM => "a" * 64, LINUX_X64 => "b" * 64}
    hashes = {
      "https://example.invalid/#{DARWIN_ARM}" => "a" * 64,
      "https://example.invalid/#{LINUX_X64}"  => "c" * 64, # tampered
    }

    expect_raises(TapToLatest::Error, /1 of 2 assets failed verification/) do
      verifier(sums, assets, hashes).verify(assets)
    end
  end

  it "reports every mismatching asset" do
    assets = [asset(DARWIN_ARM), asset(LINUX_X64)]
    sums = {DARWIN_ARM => "a" * 64, LINUX_X64 => "b" * 64}
    hashes = {
      "https://example.invalid/#{DARWIN_ARM}" => "f" * 64,
      "https://example.invalid/#{LINUX_X64}"  => "f" * 64,
    }

    expect_raises(TapToLatest::Error, /2 of 2 assets failed verification/) do
      verifier(sums, assets, hashes).verify(assets)
    end
  end

  it "fails when a platform asset is missing from the checksums file" do
    assets = [asset(DARWIN_ARM)]
    hashes = {"https://example.invalid/#{DARWIN_ARM}" => "a" * 64}

    expect_raises(TapToLatest::Error, /not listed in SHA256SUMS.txt/) do
      verifier({LINUX_X64 => "b" * 64}, assets, hashes).verify(assets)
    end
  end

  it "ignores assets that are neither platform builds nor listed" do
    assets = [asset(DARWIN_ARM), asset("tool-v1.0.0.sbom")]
    sums = {DARWIN_ARM => "a" * 64}
    hashes = {"https://example.invalid/#{DARWIN_ARM}" => "a" * 64}

    bottles = verifier(sums, assets, hashes).verify(assets)
    bottles.size.should eq 1
  end

  it "fails when nothing usable is left" do
    assets = [asset("tool-v1.0.0.sbom")]

    expect_raises(TapToLatest::Error, /no verified platform assets/) do
      verifier({} of String => String, assets, {} of String => String).verify(assets)
    end
  end
end
