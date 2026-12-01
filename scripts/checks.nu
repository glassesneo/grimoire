# Selects from Nix-owned dependency metadata; module dependencies are never
# inferred here.
def within [path: string, directory: string] {
  $path == $directory or ($path | str starts-with $"($directory)/")
}

def in-check-directory [change: record] {
  let path = $change.path
  (($path | str starts-with 'checks/') or ($path | str starts-with 'tests/')) and (($path | split row '/' | length) >= 3) and not (($change.status in [A D]) and ($path | path basename) == 'default.nix')
}

def unchecked [path: string] {
  (within $path 'abstractions/hosts') or ($path in [README.org AGENTS.md]) or (within $path docs) or ((within $path .agents) and ($path | str ends-with '.md'))
}

export def changed-pins [before: record, after: record]: nothing -> list<string> {
  let before_entries = $before | reject --optional '$declared'
  let after_entries = $after | reject --optional '$declared'
  let before_decl = $before | get --optional '$declared' | default {}
  let after_decl = $after | get --optional '$declared' | default {}
  let entry_keys = ($before_entries | columns) ++ ($after_entries | columns) | uniq
  let decl_keys = ($before_decl | columns) ++ ($after_decl | columns) | uniq
  let moved = $entry_keys | where {|pin| ($before_entries | get --optional $pin) != ($after_entries | get --optional $pin) }
  let redeclared = $decl_keys | where {|pin| ($before_decl | get --optional $pin) != ($after_decl | get --optional $pin) }
  $moved ++ $redeclared | uniq | sort
}

export def select-checks [metadata: record, changes: list<record>] {
  let all = $metadata.checkNames
  let pin_checks = $metadata.pinChecks? | default {}
  $changes | each {|change|
    let path = $change.path
    let structural = ($change.status in [A D]) and ($path | str starts-with 'abstractions/modules/') and ($path | path basename) == 'default.nix'
    let bun = if (($path | path basename) in [package.json bun.lock bun.nix]) { ['bun-lock'] } else { [] }
    if $path == '.tack/pins.lock.json' {
      if $change.status == 'M' and ($change.pins? != null) {
        $change.pins | each {|pin| if ($pin in ($pin_checks | columns)) { $pin_checks | get $pin } else { $all } } | flatten
      } else {
        $all
      }
    } else {
      let global = ($path in [git-hooks.nix justfile flake.nix .oxlintrc.json checks/default.nix]) or ([.tack adapters extensions lib scripts just] | any {|directory| within $path $directory })
      if $structural or $global { $all } else {
        let owners = $metadata.moduleRoots | where {|root| within $path $root.directory } | sort-by {|root| $root.directory | str length } --reverse
        if ($owners | is-not-empty) { $owners.0.affectedChecks ++ $bun } else {
          let checks = $metadata.directoryChecks ++ $metadata.hostChecks | where {|check| within $path $check.directory }
          if ($checks | is-not-empty) { $checks.name ++ $bun } else if (in-check-directory $change) or (unchecked $path) { [] } else { $all }
        }
      }
    }
  } | flatten | where {|name| $name in $all and $name != 'formatting' } | uniq | sort
}

# nix-fast-build records an attribute name that contains `.` inside the quotes
# Nix uses for that path segment.
def check-name [attr: string] {
  $attr | str trim --char '"'
}

export def build-checks [flake: string, system: string, names: list<string>] {
  if ($names | is-empty) { return }
  let json = $names | to json --raw
  if ($json | str contains "''") or ($json | str contains '${') {
    error make {msg: $"Check names cannot be passed to nix-fast-build: ($json)"}
  }
  let select = $"checks: builtins.intersectAttrs \(builtins.listToAttrs \(map \(name: {inherit name; value = null;}\) \(builtins.fromJSON ''($json)''\)\)\) checks"
  let file = mktemp --tmpdir repository-checks.XXXXXX
  try {
    let failure = try {
      # Bounds build requests independently of Nix's local max-jobs, which may
      # be zero.
      ^nix-fast-build --no-nom --max-jobs 4 --eval-workers 4 --flake $"($flake)#checks.($system)" --select $select --result-file $file
      null
    } catch {|error| $error }
    # A run that fails before writing results leaves the file empty.
    let results = try { open --raw $file | from json | get results } catch { [] }
    let failed = $results | where success == false | each {|result| check-name $result.attr } | uniq | sort
    if ($failed | is-not-empty) { error make {msg: $"Failed checks: ($failed | str join ', ')"} }
    if $failure != null { error make $failure }
    let built = $results | where {|result| $result.type == 'BUILD' and $result.success } | each {|result| check-name $result.attr }
    let missing = $names | where {|name| $name not-in $built }
    if ($missing | is-not-empty) { error make {msg: $"nix-fast-build reported no build of: ($missing | str join ', ')"} }
  } finally {
    rm --force $file
  }
}
