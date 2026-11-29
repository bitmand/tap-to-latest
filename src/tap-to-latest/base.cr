module TapToLatest
  VERSION = "0.1.0"

  # Any expected failure: everything the user should see as a clean error
  # message instead of a backtrace.
  class Error < Exception
  end
end
