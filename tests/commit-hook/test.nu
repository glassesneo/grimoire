use std/assert

def --wrapped git [...args: string]: nothing -> string {
  let result = ^git ...$args | complete
  if $result.exit_code != 0 {
    error make {msg: $"git ($args | str join ' ') failed: ($result.stdout)($result.stderr)"}
  }
  $result.stdout
}

def with-repo [hooks: string, action: closure] {
  let previous = $env.PWD
  let directory = mktemp -d
  try {
    cd $directory
    git init -q | ignore
    git config user.email test@example.invalid | ignore
    git config user.name Test | ignore
    "original\n" | save sample.nix
    "obsolete\n" | save obsolete.txt
    "other\n" | save other.txt
    "ignored\n" | save .gitignore
    git add . | ignore
    git commit -qm initial | ignore
    git config core.hooksPath $hooks | ignore
    "needs formatting\n" | save --force sample.nix
    git add sample.nix | ignore
    with-env {NIX_CALLS: ($directory | path join .git nix-calls), FMT_TARGETS: ($directory | path join .git fmt-targets), SNAPSHOTS: ($directory | path join .git snapshots), PUSH_CONTENTS: ($directory | path join .git push-contents), CHECK_BUILDS: ($directory | path join .git check-builds), EXPECT_OTHER: "other\n", NIX_CONFIG: "max-jobs = 0"} {
      do $action
      if ($env.SNAPSHOTS | path exists) {
        for snapshot in (open --raw $env.SNAPSHOTS | lines | uniq) {
          assert (not ($snapshot | path exists))
          assert (not ($"($snapshot).index" | path exists))
          assert (not ($"($snapshot).tar" | path exists))
        }
      }
    }
  } finally {
    cd $previous
    rm --recursive --force $directory
  }
}

def test-push [hooks: string] {
  for mode in [success check-failure archive-failure crash omit] {
    let fail = $mode != 'success'
    with-repo $hooks {
      git reset --hard HEAD | ignore
      "one\n" | save push-marker
      git add push-marker | ignore
      git -c core.hooksPath=/dev/null commit -qm one | ignore
      let one = git rev-parse HEAD | str trim
      git tag -a sent-tag -m tag $one | ignore
      let tag = git rev-parse sent-tag | str trim
      git -c core.hooksPath=/dev/null commit --allow-empty -qm same-tree | ignore
      let same = git rev-parse HEAD | str trim
      "two\n" | save --force push-marker
      git add push-marker | ignore
      git -c core.hooksPath=/dev/null commit -qm two | ignore
      let two = git rev-parse HEAD | str trim
      let blob = git rev-parse HEAD:push-marker | str trim
      git checkout -q $one | ignore
      "dirty\n" | save --force sample.nix
      "untracked\n" | save dirty-only
      "staged\n" | save --force other.txt
      git add other.txt | ignore
      let index = git write-tree
      let status = git status --porcelain
      let diff = git diff
      let zero = '0000000000000000000000000000000000000000'
      let updates = [
        $"refs/heads/other ($two) refs/heads/other ($zero)"
        $"refs/tags/sent-tag ($tag) refs/tags/sent-tag ($zero)"
        $"refs/heads/same ($same) refs/heads/same ($zero)"
        $"refs/heads/deleted ($zero) refs/heads/deleted ($one)"
        $"refs/tags/blob ($blob) refs/tags/blob ($zero)"
      ] | str join "\n"
      let result = with-env {
        FAIL_CHECK: (if $mode == 'check-failure' { '1' } else { '' })
        FAIL_ARCHIVE: (if $mode == 'archive-failure' { '1' } else { '' })
        FAST_BUILD_CRASH: (if $mode == 'crash' { '1' } else { '' })
        FAST_BUILD_OMIT: (if $mode == 'omit' { 'selected.case' } else { '' })
      } {
        $updates | ^($hooks | path join pre-push) origin unused | complete
      }
      assert equal ($result.exit_code != 0) $fail ($result.stdout + $result.stderr)
      if $mode == 'archive-failure' {
        assert (not ($env.NIX_CALLS | path exists))
        assert (not ($env.PUSH_CONTENTS | path exists))
      } else if $mode in [crash omit] {
        assert equal (open --raw $env.NIX_CALLS) "eval\neval\nfast-build\n"
        if $mode == 'omit' {
          assert (($result.stdout + $result.stderr) | str contains 'no build of: selected.case')
        }
      } else {
        assert equal (open --raw $env.NIX_CALLS) (if $fail { "eval\neval\nfast-build\n" } else { "eval\neval\nfast-build\neval\neval\nfast-build\n" })
        assert equal (open --raw $env.PUSH_CONTENTS) (if $fail { "two\n" } else { "two\none\n" })
        let built = ls --short-names $env.CHECK_BUILDS | get name | sort
        assert equal $built (if $fail { [two-formatting two-selected.case] } else { [one-formatting one-selected.case two-formatting two-selected.case] })
        rm --recursive $env.CHECK_BUILDS
      }
      assert equal (git write-tree) $index
      assert equal (git status --porcelain) $status
      assert equal (git diff) $diff
      assert equal (git rev-parse HEAD | str trim) $one
      if $mode == 'success' {
        rm --force $env.NIX_CALLS
        $"refs/heads/deleted ($zero) refs/heads/deleted ($one)\nrefs/tags/blob ($blob) refs/tags/blob ($zero)\n" | ^($hooks | path join pre-push) origin unused
        assert (not ($env.NIX_CALLS | path exists))
        let missing = 'ffffffffffffffffffffffffffffffffffffffff'
        let invalid = $"refs/heads/missing ($missing) refs/heads/missing ($zero)\n" | ^($hooks | path join pre-push) origin unused | complete
        assert ($invalid.exit_code != 0)
        assert (not ($env.NIX_CALLS | path exists))
      }
    }
  }
}

def main [hooks: string] {
  for pending in [sample.nix hook-new.txt] {
    with-repo $hooks {
      "keep this work\n" | save --force $pending
      let before_index = git write-tree
      let before_status = git status --porcelain
      let before_diff = git diff
      let result = ^git commit -m blocked | complete
      assert ($result.exit_code != 0)
      assert (($result.stdout + $result.stderr) | str contains $pending)
      assert equal (git write-tree) $before_index
      assert equal (git status --porcelain) $before_status
      assert equal (git diff) $before_diff
      assert equal (open --raw $pending) "keep this work\n"
      assert equal (open --raw $env.NIX_CALLS) "treefmt\n"
    }
  }

  with-repo $hooks {
    "not part of the commit\n" | save ignored
    "unstaged edit\n" | save --force other.txt
    "later commit\n" | save later.txt
    "already staged\n" | save user-change.txt
    git add user-change.txt | ignore
    let result = ^git commit -m automated | complete
    let output = $result.stdout + $result.stderr
    assert equal $result.exit_code 0 $output
    assert equal (open --raw $env.NIX_CALLS) "treefmt\n"
    assert equal (open --raw $env.FMT_TARGETS | lines | get 0 | from json | sort) [sample.nix user-change.txt]
    assert ($output | str contains sample.nix)
    assert ($output | str contains hook-new.txt)
    assert (not ($output | lines | any {|line|
      ($line | str contains user-change.txt) and ($line | str contains '|')
    }))
    assert equal (git show :sample.nix) "formatted\n"
    assert equal (git show :hook-new.txt) "created by hook\n"
    assert equal (git show :other.txt) "other\n"
    assert equal (git ls-files obsolete.txt ignored later.txt) ""
    assert equal (open --raw sample.nix) "formatted\n"
    assert equal (open --raw hook-new.txt) "created by hook\n"
    assert (not ('obsolete.txt' | path exists))
    assert equal (open --raw other.txt) "unstaged edit\n"
    assert equal (open --raw later.txt) "later commit\n"
    assert equal (git diff --name-only) "other.txt\n"
    assert equal (git status --porcelain) " M other.txt\n?? later.txt\n"
  }

  with-repo $hooks {
    "staged portion\n" | save --force other.txt
    git add other.txt | ignore
    "staged portion\nunstaged remainder\n" | save --force other.txt
    let result = with-env {EXPECT_OTHER: "staged portion\n"} { ^git commit -m partial | complete }
    assert equal $result.exit_code 0 ($result.stdout + $result.stderr)
    assert equal (git show HEAD:other.txt) "staged portion\n"
    assert equal (open --raw other.txt) "staged portion\nunstaged remainder\n"
    assert equal (git diff --name-only) "other.txt\n"
  }

  with-repo $hooks {
    "all edits\n" | save --force other.txt
    let result = with-env {EXPECT_OTHER: "all edits\n"} {
      ^git commit -am all | complete
    }
    assert equal $result.exit_code 0 ($result.stdout + $result.stderr)
    assert equal (git show HEAD:sample.nix) "formatted\n"
    assert equal (git show HEAD:other.txt) "all edits\n"
    assert equal (git status --porcelain) ""
  }

  with-repo $hooks {
    git reset --hard HEAD | ignore
    git rm -q obsolete.txt | ignore
    let result = ^git commit -m deletion-only | complete
    assert equal $result.exit_code 0 ($result.stdout + $result.stderr)
    assert (not ($env.NIX_CALLS | path exists))
  }

  with-repo $hooks {
    git update-ref -d HEAD | ignore
    let result = ^git commit -m initial-with-hook | complete
    assert equal $result.exit_code 0 ($result.stdout + $result.stderr)
    assert equal (git show HEAD:sample.nix) "formatted\n"
  }

  with-repo $hooks {
    let odd = "odd\tname\n.nix"
    "tracked\n" | save $odd
    git add $odd | ignore
    let result = ^git commit -m odd | complete
    assert equal $result.exit_code 0 ($result.stdout + $result.stderr)
    assert equal (git show $"HEAD:($odd)") "tracked\n"
  }

  with-repo $hooks {
    let before_index = git write-tree
    let result = with-env {FAIL_FMT: "1"} {
      ^git commit -m 'format failure' | complete
    }
    assert ($result.exit_code != 0)
    assert equal (open --raw $env.NIX_CALLS) "treefmt\n"
    assert equal (open --raw sample.nix) "needs formatting\n"
    assert equal (git write-tree) $before_index
    assert equal (git status --porcelain) "M  sample.nix\n"
  }

  test-push $hooks
}
