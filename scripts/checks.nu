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
