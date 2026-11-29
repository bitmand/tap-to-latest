require "colorize"

module TapToLatest
  # Colorized progress output. Everything goes to STDERR by default so STDOUT
  # stays clean for `--dry-run` (the rendered formula).
  module UI
    extend self

    class_property io : IO = STDERR

    def setup : Nil
      Colorize.enabled = Colorize.default_enabled?(STDERR, STDERR)
    end

    def step(message : String) : Nil
      UI.io.puts "#{"==>".colorize(:cyan).bold} #{message.colorize.bold}"
    end

    def ok(message : String) : Nil
      UI.io.puts "  #{"✓".colorize(:green).bold} #{message}"
    end

    def bad(message : String) : Nil
      UI.io.puts "  #{"✗".colorize(:red).bold} #{message}"
    end

    def item(message : String) : Nil
      UI.io.puts "  #{"·".colorize(:dark_gray)} #{message}"
    end

    def note(message : String) : Nil
      UI.io.puts "  #{message.colorize(:dark_gray)}"
    end

    def error(message : String) : Nil
      UI.io.puts "#{"error:".colorize(:red).bold} #{message}"
    end

    def dim(text : String) : String
      text.colorize(:dark_gray).to_s
    end

    def highlight(text : String) : String
      text.colorize(:yellow).to_s
    end
  end
end
