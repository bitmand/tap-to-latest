module TapToLatest
  # Read from shard.yml at compile time so there is a single source of truth.
  VERSION = {{ read_file("#{__DIR__}/../../shard.yml").split("\nversion:")[1].split("\n")[0].strip }}

  # Any expected failure: everything the user should see as a clean error
  # message instead of a backtrace.
  class Error < Exception
  end
end
