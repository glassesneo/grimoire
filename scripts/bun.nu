def project [manifest: path]: nothing -> path {
  let manifest = $manifest | path expand
  if ($manifest | path basename) != "package.json" or not ($manifest | path exists) {
    error make {msg: $"expected an existing package.json, got ($manifest)"}
  }
  $manifest | path dirname
}

def regenerate [dir: path] {
  cd $dir
  ^bun2nix --lock-file bun.lock --output-file bun.nix
}

def run-bun [manifest: path, args: list<string>] {
  let dir = project $manifest
  do {
    cd $dir
    ^bun ...$args
  }
  regenerate $dir
}

def matches-pattern [pattern: string, pkg: string]: nothing -> bool {
  if ($pattern | str ends-with '*') {
    $pkg | str starts-with ($pattern | str substring 0..<-1)
  } else {
    $pkg == $pattern
  }
}

export def rewrite-manifest [relative: string, data: record, pins: record]: nothing -> record {
  let sections = [dependencies devDependencies] | where {|section| $section in ($data | columns) }
  let deps = $sections | each {|section| $data | get $section | columns } | flatten
  let unmatched = $pins | columns | where {|pattern| not ($deps | any {|pkg| matches-pattern $pattern $pkg }) }
  if ($unmatched | is-not-empty) {
    error make --unspanned {msg: $"($relative): pin pattern '($unmatched.0)' matches no dependency in package.json"}
  }
  $sections | reduce --fold $data {|section, acc|
    let updated = $acc | get $section | transpose pkg version | reduce --fold {} {|row, map|
      let matched = $pins | transpose pattern target | where {|pin| matches-pattern $pin.pattern $row.pkg } | get target | uniq
      if ($matched | length) > 1 {
        error make --unspanned {msg: $"($relative): conflicting pin versions for ($row.pkg): ($matched | str join ', ')"}
      }
      $map | insert $row.pkg (if ($matched | is-empty) { $row.version } else { $matched.0 })
    }
    $acc | upsert $section $updated
  }
}

def declared-manifests [root: string]: nothing -> record {
  let system = ^nix eval --impure --raw --expr builtins.currentSystem | str trim
  ^nix eval --json --no-update-lock-file $"($root)#lib.bun.($system)" | from json
}

def main [] {
  help main
}

def --wrapped "main add" [manifest: path, ...packages: string] {
  run-bun $manifest ["add" ...$packages]
}

def --wrapped "main remove" [manifest: path, ...packages: string] {
  run-bun $manifest ["remove" ...$packages]
}

def --wrapped "main update" [manifest: path, ...packages: string] {
  run-bun $manifest ["update" ...$packages]
}

def "main sync" [manifest: path] {
  run-bun $manifest ["install"]
}

def "main align" [manifest?: string] {
  let root = ^git rev-parse --show-toplevel | str trim
  let declared = declared-manifests $root
  let targets = if ($manifest | is-empty) {
    $declared | columns | sort
  } else {
    let dir = project $manifest
    let rel = ($dir | path join package.json) | path relative-to $root
    if $rel not-in ($declared | columns) {
      error make --unspanned {msg: $"($rel) has no Nix-pinned dependencies in myconfig.bun.manifests"}
    }
    [$rel]
  }
  let aligned = $targets | each {|rel|
    let file = $root | path join $rel
    let dir = $file | path dirname
    let before = open --raw $file | from json
    let after = rewrite-manifest $rel $before ($declared | get $rel)
    let lock_missing = not (($dir | path join bun.lock | path exists) and ($dir | path join bun.nix | path exists))
    if $after != $before or $lock_missing {
      ($after | to json --indent 2) + "\n" | save --force $file
      run-bun $file ["install"]
      $rel
    } else {
      null
    }
  } | compact
  if ($aligned | is-empty) {
    print "every declared Bun manifest is aligned"
  } else {
    $aligned | each {|rel| print $"aligned ($rel)" } | ignore
  }
}

export alias add = main add
export alias remove = main remove
export alias update = main update
export alias sync = main sync
export alias align = main align
