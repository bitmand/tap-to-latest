require "spec"
require "../src/tap-to-latest/checksums"
require "../src/tap-to-latest/platform"
require "../src/tap-to-latest/formula"
require "../src/tap-to-latest/verifier"

# Keep progress output out of the spec report.
Spec.before_each { TapToLatest::UI.io = IO::Memory.new }
