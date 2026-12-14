def load-manifest []: nothing -> record {
  open ($env.SCAFFOLD_DATA | path join "manifest.json")
}

def format-template-list [manifest: record]: nothing -> string {
  let names = ($manifest | columns | sort)
  let width = ($names | each { str length } | math max)
  $names
  | each {|name|
    let entry = ($manifest | get $name)
    let padded = ($name | fill --alignment left --width $width)
    $"  ($padded)  [($entry.kind)]  ($entry.description)"
  }
  | str join "\n"
}

def usage [manifest: record]: nothing -> string {
  $"Usage:
  scaffold list
  scaffold [OPTIONS] <template> [-- <command>...]

Initialize a Nix development environment from a grimoire template.
Pass a bootstrap command after `--` to run it inside the template's
environment in an empty target directory before writing Nix files.

Options:
  --flake           Also generate flake.nix \(tack templates only\)
  --dir <path>      Target directory \(default: current directory\)
  --update          Lock all inputs to latest upstream instead of grimoire's seed
  --force           Overwrite existing files in target directory
  -h, --help        Show this help message

Templates:
(format-template-list $manifest)"
}

def fail [message: string] {
  print --stderr $"scaffold: ($message)"
  exit 1
}

def list-files [root: string, rel: string = ""]: nothing -> list<string> {
  let dir = if ($rel | is-empty) { $root } else { $root | path join $rel }
  let entries = (ls -a $dir)
  mut files = []
  for entry in $entries {
    let name = ($entry.name | path basename)
    let child = if ($rel | is-empty) { $name } else { $rel | path join $name }
    if $entry.type == "dir" {
      $files = ($files | append (list-files $root $child))
    } else {
      $files = ($files | append $child)
    }
  }
  $files | sort
}

def copy-tree [src_root: string, dst_root: string] {
  for rel in (list-files $src_root) {
    let src = ($src_root | path join $rel)
    let dst = ($dst_root | path join $rel)
    mkdir ($dst | path dirname)
    ^cp $src $dst
    ^chmod u+w $dst
  }
}

def merge-gitignore [src: string, dst: string]: nothing -> string {
  let existing_raw = (open --raw $dst)
  let existing_lines = ($existing_raw | lines)
  let template_lines = (open --raw $src | lines | where {|line| not ($line | is-empty) })
  let missing = ($template_lines | where {|line| not ($line in $existing_lines) })
  if ($missing | is-empty) {
    return "unchanged"
  }
  let prefix = if ($existing_raw | is-empty) or ($existing_raw | str ends-with "\n") {
    $existing_raw
  } else {
    $"($existing_raw)\n"
  }
  let addition = (($missing | str join "\n") + "\n")
  $"($prefix)($addition)" | save --force $dst
  "merged"
}

def resolve-locks [staging: string, spec: record, update_locks: bool] {
  let tack = $env.SCAFFOLD_TACK
  let nix = ($env.SCAFFOLD_NIX? | default "nix")
  if $spec.kind == "tack" {
    if $update_locks {
      print --stderr "scaffold: updating all tack pins..."
      do { cd $staging; ^$tack update }
    } else if not ($spec.extraPins | is-empty) {
      print --stderr $"scaffold: locking ($spec.extraPins | str join ', ')..."
      do { cd $staging; ^$tack update ...$spec.extraPins }
    }
  } else {
    if $update_locks {
      print --stderr "scaffold: updating flake inputs..."
      do { cd $staging; ^$nix flake update }
    } else if not ($spec.extraPins | is-empty) {
      print --stderr "scaffold: locking flake inputs..."
      do { cd $staging; ^$nix flake lock }
    }
  }
}

def run-bootstrap [staging: string, target: string, spec: record, cmd: list<string>] {
  let nix = ($env.SCAFFOLD_NIX? | default "nix")
  if $spec.kind == "tack" {
    let shell_file = ($staging | path join "shell.nix")
    do { cd $target; ^$nix develop -f $shell_file -c ...$cmd }
  } else {
    do { cd $target; ^$nix develop $"path:($staging)" -c ...$cmd }
  }
}

def apply-staged [staging: string, target: string, force: bool]: nothing -> list<string> {
  let rels = (list-files $staging)
  mut conflicts = []
  for rel in $rels {
    let dst = ($target | path join $rel)
    if ($dst | path exists) and (not $force) and ($rel != ".gitignore") {
      $conflicts = ($conflicts | append $rel)
    }
  }
  if not ($conflicts | is-empty) {
    let list = ($conflicts | each {|p| $"  ($p)" } | str join "\n")
    error make {
      msg: $"target directory already contains conflicting files:\n($list)\nRe-run with --force to overwrite."
    }
  }

  mut actions = []
  for rel in $rels {
    let src = ($staging | path join $rel)
    let dst = ($target | path join $rel)
    if ($rel == ".gitignore") and ($dst | path exists) and (not $force) {
      let state = (merge-gitignore $src $dst)
      $actions = ($actions | append $"  ($state) ($rel)")
    } else {
      let existed = ($dst | path exists)
      mkdir ($dst | path dirname)
      ^cp $src $dst
      ^chmod u+w $dst
      let verb = if $existed { "overwrote" } else { "created" }
      $actions = ($actions | append $"  ($verb) ($rel)")
    }
  }
  $actions
}

def --wrapped main [...raw_args] {
  let args = ($raw_args | each { into string })
  let manifest = (load-manifest)

  if ($args | is-empty) {
    print --stderr (usage $manifest)
    exit 1
  }

  let sep_indices = ($args | enumerate | where item == "--" | get index)
  let has_sep = not ($sep_indices | is-empty)
  let sep = if $has_sep { $sep_indices | first } else { $args | length }
  let left = ($args | slice 0..<$sep)
  let bootstrap_cmd = if $has_sep { $args | slice ($sep + 1).. } else { [] }

  if $has_sep and ($bootstrap_cmd | is-empty) {
    fail "missing command after `--`"
  }

  mut with_flake = false
  mut update_locks = false
  mut force = false
  mut target_dir = "."
  mut positionals = []
  mut i = 0
  let n = ($left | length)

  while $i < $n {
    let arg = ($left | get $i)
    if ($arg == "-h") or ($arg == "--help") {
      print (usage $manifest)
      exit 0
    } else if $arg == "--flake" {
      $with_flake = true
    } else if $arg == "--update" {
      $update_locks = true
    } else if $arg == "--force" {
      $force = true
    } else if $arg == "--dir" {
      if ($i + 1) >= $n {
        fail "--dir requires a path argument"
      }
      $i = $i + 1
      $target_dir = ($left | get $i)
    } else if ($arg | str starts-with "--dir=") {
      let val = ($arg | str substring 6..)
      if ($val | is-empty) {
        fail "--dir requires a non-empty path argument"
      }
      $target_dir = $val
    } else if ($arg | str starts-with "-") {
      fail $"unknown option `($arg)`. Run `scaffold --help` for usage."
    } else {
      $positionals = ($positionals | append $arg)
    }
    $i = $i + 1
  }

  if ($positionals | is-empty) {
    fail "missing template name. Run `scaffold list` to see available templates."
  }

  let first = ($positionals | first)
  if $first == "list" {
    if (($positionals | length) > 1) or $has_sep or $with_flake or $update_locks or $force or ($target_dir != ".") {
      fail "`scaffold list` takes no options or additional arguments"
    }
    print (format-template-list $manifest)
    exit 0
  }

  if ($positionals | length) > 1 {
    fail $"unexpected argument `($positionals | get 1)`. Pass bootstrap commands after `--`."
  }

  let template = $first
  if not ($template in ($manifest | columns)) {
    let available = ($manifest | columns | sort | str join ", ")
    fail $"unknown template `($template)`. Available templates: ($available)"
  }

  let spec = ($manifest | get $template)
  if $with_flake and ($spec.kind == "flake") {
    fail $"`($template)` is already a pure flake template; omit --flake."
  }

  let target = ($target_dir | path expand)
  let staging = (^mktemp -d | str trim | path expand)
  let tpl_root = ($env.SCAFFOLD_DATA | path join "templates" $template)

  try {
    copy-tree ($tpl_root | path join "common") $staging
    if $with_flake {
      copy-tree ($tpl_root | path join "flake") $staging
    }

    resolve-locks $staging $spec $update_locks

    mkdir $target
    if not ($bootstrap_cmd | is-empty) {
      run-bootstrap $staging $target $spec $bootstrap_cmd
    }

    let actions = (apply-staged $staging $target $force)
    rm -rf $staging

    print $"Initialized `($template)` in ($target):"
    print ($actions | str join "\n")
    print "Next: run `direnv allow` to activate the shell."
  } catch {|err|
    rm -rf $staging
    print --stderr $"scaffold: ($err.msg)"
    exit 1
  }
}
