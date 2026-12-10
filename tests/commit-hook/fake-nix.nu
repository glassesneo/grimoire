use std/assert

def flag [args: list<string>, name: string] {
  $args | get (($args | enumerate | where item == $name | get 0.index) + 1)
}

def fast-build [args: list<string>, check: closure] {
  let select = flag $args '--select'
  let results = flag $args '--result-file'
  assert equal $env.NIX_CONFIG 'max-jobs = 0'
  assert equal $args [fast-build --no-nom --max-jobs '4' --eval-workers '4' --flake 'path:.#checks.test-system' --select $select --result-file $results]
  if ($env.FAST_BUILD_CRASH? | is-not-empty) { exit 1 }
  let names = $select | parse --regex "fromJSON ''(?<json>.*)''" | get 0.json | from json | where {|name| $name != $env.FAST_BUILD_OMIT? }
  let entries = $names | each {|name|
    let success = do $check $name
    {type: BUILD, attr: $name, success: $success, error: (if $success { null } else { 'build exited with 1' })}
  }
  {results: $entries} | to json | save --force $results
  if ($entries | any {|entry| not $entry.success }) { exit 1 }
}

def push [args: list<string>] {
  let marker = open --raw push-marker
  assert ($marker in ["one\n" "two\n"])
  assert (not ('dirty-only' | path exists))
  assert equal (open --raw sample.nix) "original\n"
  match $args.0 {
    eval => {
      if '--raw' in $args { print 'test-system' } else {
        assert equal $args [eval --json --no-update-lock-file 'path:.#lib.checks.test-system.checkNames']
        ['selected.case' formatting] | to json | print
      }
    }
    fast-build => {
      fast-build $args {|name|
        mkdir $env.CHECK_BUILDS
        touch ($env.CHECK_BUILDS | path join $"($marker | str trim)-($name)")
        if $name == formatting { $marker | save --append $env.PUSH_CONTENTS }
        $env.FAIL_CHECK? | is-empty
      }
    }
    _ => { error make {msg: $"Unexpected Nix command in the push gate: ($args.0)"} }
  }
}

def --wrapped main [...args: string] {
  do --capture-errors {
    let command = $args.0
    $"($command)\n" | save --append $env.NIX_CALLS
    $"($env.PWD)\n" | save --append $env.SNAPSHOTS
    if ('push-marker' | path exists) { push $args; return }
    match $command {
      treefmt => {
        let rest = $args | skip 1
        assert equal ($rest | take 3) ['--no-cache' '--on-unmatched=debug' '--']
        let targets = $rest | skip 3
        if ($env.FMT_TARGETS? | is-not-empty) {
          ($targets | to json --raw) + "\n" | save --append $env.FMT_TARGETS
        }
        assert equal (open --raw other.txt) $env.EXPECT_OTHER
        assert (not ('later.txt' | path exists))
        assert (not ('ignored' | path exists))
        if 'sample.nix' in $targets {
          "formatted\n" | save --force sample.nix
          "created by hook\n" | save --force hook-new.txt
          rm --force obsolete.txt
        }
        if ($env.FAIL_FMT? | is-not-empty) { exit 1 }
      }
      _ => { error make {msg: $"Unexpected command in commit hook: ($command)"} }
    }
  }
}
