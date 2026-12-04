require "./iniad"

exit Iniad.run(ARGV, ENV.to_h, STDOUT, STDERR)
