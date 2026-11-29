require "./spec_helper"

include TapToLatest

private def bottle(platform : Platform, name : String, sha : String)
  Bottle.new(
    platform: platform,
    asset_name: name,
    url: "https://github.com/bitmand/claude-statusline/releases/download/v0.2.2/#{name}",
    sha256: sha,
    size: 1234_i64,
  )
end

describe TapToLatest::Checksums do
  it "parses sha256sum output" do
    sums = Checksums.parse(<<-SUMS, "SHA256SUMS.txt")
      #{"a" * 64}  tool-v1.0.0-darwin-arm64.tar.gz
      #{"b" * 64} *tool-v1.0.0-linux-x86_64.tar.gz
      SUMS

    sums.size.should eq 2
    sums["tool-v1.0.0-darwin-arm64.tar.gz"].should eq "a" * 64
    sums["tool-v1.0.0-linux-x86_64.tar.gz"].should eq "b" * 64
    sums["missing"].should be_nil
  end

  it "skips blank lines and comments" do
    Checksums.parse("\n# a comment\n#{"c" * 64}  tool\n", "sums").size.should eq 1
  end

  it "rejects a line that is not a checksum" do
    expect_raises(TapToLatest::Error, /not a sha256 digest/) do
      Checksums.parse("deadbeef  tool\n", "sums")
    end
  end

  it "rejects an empty file" do
    expect_raises(TapToLatest::Error, /no checksums/) { Checksums.parse("\n", "sums") }
  end

  it "recognises checksum file names" do
    Checksums.checksums_name?("SHA256SUMS.txt").should be_true
    Checksums.checksums_name?("sha256sums").should be_true
    Checksums.checksums_name?("checksums.txt").should be_true
    Checksums.checksums_name?("tool-v1-linux-x86_64.tar.gz").should be_false
  end
end

describe TapToLatest::Platform do
  it "reads os and arch from asset names" do
    Platform.from_asset_name("tool-v1-darwin-arm64.tar.gz").should eq Platform.new(Os::MacOS, Arch::Arm64)
    Platform.from_asset_name("tool-v1-macos-x86_64.tar.gz").should eq Platform.new(Os::MacOS, Arch::X86_64)
    Platform.from_asset_name("tool-v1-linux-aarch64").should eq Platform.new(Os::Linux, Arch::Arm64)
    Platform.from_asset_name("tool-v1-linux-amd64.zip").should eq Platform.new(Os::Linux, Arch::X86_64)
  end

  it "returns nil for unknown platforms" do
    Platform.from_asset_name("tool-v1-windows-x86_64.zip").should be_nil
    Platform.from_asset_name("tool-v1-linux-riscv64").should be_nil
    Platform.from_asset_name("SHA256SUMS.txt").should be_nil
  end
end

describe TapToLatest::Formula do
  it "derives the Homebrew class name" do
    Formula.class_name("claude-statusline").should eq "ClaudeStatusline"
    Formula.class_name("buckit").should eq "Buckit"
    Formula.class_name("foo_bar-baz").should eq "FooBarBaz"
  end

  it "renders a formula for archive assets" do
    formula = Formula.new(
      repo: "claude-statusline",
      version: "0.2.2",
      desc: "A Claude Code statusline.",
      homepage: "https://github.com/bitmand/claude-statusline",
      license: "MIT",
      bottles: [
        bottle(Platform.new(Os::MacOS, Arch::Arm64), "claude-statusline-v0.2.2-darwin-arm64.tar.gz", "a" * 64),
        bottle(Platform.new(Os::Linux, Arch::X86_64), "claude-statusline-v0.2.2-linux-x86_64.tar.gz", "b" * 64),
      ],
    )

    formula.render.should eq <<-RUBY
      class ClaudeStatusline < Formula
        desc "Claude Code statusline"
        homepage "https://github.com/bitmand/claude-statusline"
        version "0.2.2"
        license "MIT"

        on_macos do
          on_arm do
            url "https://github.com/bitmand/claude-statusline/releases/download/v\#{version}/claude-statusline-v\#{version}-darwin-arm64.tar.gz"
            sha256 "#{"a" * 64}"
          end
        end

        on_linux do
          on_intel do
            url "https://github.com/bitmand/claude-statusline/releases/download/v\#{version}/claude-statusline-v\#{version}-linux-x86_64.tar.gz"
            sha256 "#{"b" * 64}"
          end
        end

        def install
          bin.install "claude-statusline"
        end

        test do
          assert_match version.to_s, shell_output("\#{bin}/claude-statusline --version")
        end
      end\n
      RUBY
  end

  it "installs a bare binary through a glob" do
    formula = Formula.new(
      repo: "buckit",
      version: "0.5.3",
      desc: nil,
      homepage: "https://bitmand.dk/buckit",
      license: nil,
      bottles: [bottle(Platform.new(Os::MacOS, Arch::Arm64), "buckit-v0.5.3-darwin-arm64", "a" * 64)],
    )

    rendered = formula.render
    rendered.should contain %(bin.install Dir["buckit*"].first => "buckit")
    rendered.should contain %(desc "buckit")
    rendered.should_not contain "license"
  end
end
