require "./base"

module TapToLatest
  enum Os
    MacOS
    Linux

    def label : String
      case self
      in Os::MacOS then "macos"
      in Os::Linux then "linux"
      end
    end

    # The Homebrew DSL block that scopes a formula to this OS.
    def homebrew_block : String
      case self
      in Os::MacOS then "on_macos"
      in Os::Linux then "on_linux"
      end
    end
  end

  enum Arch
    Arm64
    X86_64

    def label : String
      case self
      in Arch::Arm64  then "arm64"
      in Arch::X86_64 then "x86_64"
      end
    end

    # The Homebrew DSL block that scopes a formula to this architecture.
    def homebrew_block : String
      case self
      in Arch::Arm64  then "on_arm"
      in Arch::X86_64 then "on_intel"
      end
    end
  end

  record Platform, os : Os, arch : Arch do
    def label : String
      "#{os.label}-#{arch.label}"
    end

    def to_s(io : IO) : Nil
      io << label
    end

    # Emission order in the generated formula.
    def self.all : Array(Platform)
      [
        Platform.new(Os::MacOS, Arch::Arm64),
        Platform.new(Os::MacOS, Arch::X86_64),
        Platform.new(Os::Linux, Arch::Arm64),
        Platform.new(Os::Linux, Arch::X86_64),
      ]
    end

    # Guesses the target platform from a release asset's file name.
    def self.from_asset_name(name : String) : Platform?
      name = name.downcase

      os = if name.matches?(/darwin|macos|mac-?os|apple|osx/)
             Os::MacOS
           elsif name.matches?(/linux/)
             Os::Linux
           end

      arch = if name.matches?(/arm64|aarch64/)
               Arch::Arm64
             elsif name.matches?(/x86[_-]?64|amd64|x64/)
               Arch::X86_64
             end

      return nil unless os && arch

      Platform.new(os, arch)
    end
  end
end
