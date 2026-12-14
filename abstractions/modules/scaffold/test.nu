use std/assert

def run-scaffold [
  args: list<string>
  --env-extra: record = {}
] {
  with-env $env_extra {
    ^$env.SCAFFOLD_BIN ...$args | complete
  }
}

def make-fake-bin [dir: string, name: string, script: string]: nothing -> string {
  let path = ($dir | path join $name)
  $"#!/bin/sh\nset -eu\n($script)\n" | save --force $path
  ^chmod +x $path
  $path
}

let tmp = (^mktemp -d | str trim)
let fake_dir = ($tmp | path join "fake-bin")
mkdir $fake_dir

# Fake tack that records invocations without touching the network.
let tack_log = ($tmp | path join "tack.log")
let fake_tack = (make-fake-bin $fake_dir "tack" $"echo \"$*\" >> ($tack_log)")

# Fake nix that records invocations and executes the `-c` command in the current directory.
let nix_log = ($tmp | path join "nix.log")
let fake_nix = (make-fake-bin $fake_dir "nix" $"
echo \"$*\" >> ($nix_log)
if [ \"$1\" = \"develop\" ]; then
  shift
  while [ \"$#\" -gt 0 ]; do
    if [ \"$1\" = \"-c\" ]; then
      shift
      exec \"$@\"
    fi
    shift
  done
fi
")

let base_env = {
  SCAFFOLD_TACK: $fake_tack
  SCAFFOLD_NIX: $fake_nix
}

# 1. `scaffold list` and `--help` list all expected templates.
let list_res = (run-scaffold ["list"] --env-extra $base_env)
assert equal $list_res.exit_code 0 "scaffold list should succeed"
for name in ["minimal" "minimal-flake" "go" "zig" "moonbit"] {
  assert ($list_res.stdout | str contains $name) $"list should mention ($name)"
}

let help_res = (run-scaffold ["--help"] --env-extra $base_env)
assert equal $help_res.exit_code 0 "scaffold --help should succeed"
assert ($help_res.stdout | str contains "--flake") "help should document --flake"

# 2. Pure-tack offline initialization (`minimal`): no tack update, no flake.nix, seeded lock matches grimoire.
let minimal_dir = ($tmp | path join "minimal-proj")
let minimal_res = (run-scaffold ["--dir" $minimal_dir "minimal"] --env-extra $base_env)
assert equal $minimal_res.exit_code 0 $"minimal init failed: ($minimal_res.stderr)"
assert (($minimal_dir | path join ".tack/default.nix") | path exists)
assert (($minimal_dir | path join ".tack/.gitignore") | path exists)
assert (($minimal_dir | path join ".tack/pins.toml") | path exists)
assert (($minimal_dir | path join ".tack/pins.lock.json") | path exists)
assert (($minimal_dir | path join "shell.nix") | path exists)
assert (($minimal_dir | path join "treefmt.nix") | path exists)
assert (($minimal_dir | path join ".envrc") | path exists)
assert (not (($minimal_dir | path join "flake.nix") | path exists)) "minimal without --flake must not create flake.nix"
assert (not ($tack_log | path exists)) "minimal must not invoke tack update offline"

let minimal_lock = (open ($minimal_dir | path join ".tack/pins.lock.json"))
assert equal $minimal_lock.nixpkgs.rev $env.EXPECTED_NIXPKGS_REV "seeded nixpkgs rev must match grimoire"
assert equal $minimal_lock.treefmt-nix.rev $env.EXPECTED_TREEFMT_REV "seeded treefmt-nix rev must match grimoire"

# 3. `--flake` adds flake.nix without devShells.
let minimal_flake_flag_dir = ($tmp | path join "minimal-with-flake")
let flake_flag_res = (run-scaffold ["--flake" "--dir" $minimal_flake_flag_dir "minimal"] --env-extra $base_env)
assert equal $flake_flag_res.exit_code 0 $"minimal --flake failed: ($flake_flag_res.stderr)"
assert (($minimal_flake_flag_dir | path join "flake.nix") | path exists)
let flake_src = (open --raw ($minimal_flake_flag_dir | path join "flake.nix"))
assert (not ($flake_src | str contains "devShells")) "tack --flake must not expose devShells"

# 4. `minimal-flake` creates pure flake with seeded flake.lock and rejects `--flake`.
let pure_flake_dir = ($tmp | path join "pure-flake")
let pure_res = (run-scaffold ["--dir" $pure_flake_dir "minimal-flake"] --env-extra $base_env)
assert equal $pure_res.exit_code 0 $"minimal-flake failed: ($pure_res.stderr)"
assert (($pure_flake_dir | path join "flake.nix") | path exists)
assert (($pure_flake_dir | path join "flake.lock") | path exists)
assert (($pure_flake_dir | path join ".envrc") | path exists)
assert (not (($pure_flake_dir | path join ".tack") | path exists))
let pure_lock = (open --raw ($pure_flake_dir | path join "flake.lock") | from json)
assert equal $pure_lock.nodes.nixpkgs.locked.rev $env.EXPECTED_NIXPKGS_REV "flake.lock nixpkgs rev must match grimoire"
assert equal $pure_lock.nodes.treefmt-nix.locked.rev $env.EXPECTED_TREEFMT_REV "flake.lock treefmt-nix rev must match grimoire"

let reject_res = (run-scaffold ["--flake" "minimal-flake"] --env-extra $base_env)
assert ($reject_res.exit_code != 0) "minimal-flake must reject --flake"

# 4b. `minimal-flake -- <cmd>` passes a canonicalized path: URI to nix develop (no symlink components).
let flake_boot_dir = ($tmp | path join "flake-boot")
let flake_boot_res = (run-scaffold ["--dir" $flake_boot_dir "minimal-flake" "--" "true"] --env-extra $base_env)
assert equal $flake_boot_res.exit_code 0 $"minimal-flake bootstrap failed: ($flake_boot_res.stderr)"
let last_nix_call = (open --raw $nix_log | lines | last)
assert ($last_nix_call | str starts-with "develop path:") "minimal-flake bootstrap must pass path: URI"
let path_arg = ($last_nix_call | split row " " | get 1 | str substring 5..)
assert equal $path_arg ($path_arg | path expand) "path: URI for minimal-flake bootstrap must be canonicalized"

# 5. Extra-pin templates (`zig`, `moonbit`) lock only their extra pin, leaving nixpkgs seeded.
let zig_dir = ($tmp | path join "zig-proj")
let zig_res = (run-scaffold ["--dir" $zig_dir "zig"] --env-extra $base_env)
assert equal $zig_res.exit_code 0 $"zig init failed: ($zig_res.stderr)"
assert equal (open --raw $tack_log | lines | last) "update zig-flake" "zig must lock only zig-flake"
assert (($zig_dir | path join ".gitignore") | path exists)

let mbt_dir = ($tmp | path join "mbt-proj")
let mbt_res = (run-scaffold ["--dir" $mbt_dir "moonbit"] --env-extra $base_env)
assert equal $mbt_res.exit_code 0 $"moonbit init failed: ($mbt_res.stderr)"
assert equal (open --raw $tack_log | lines | last) "update moonbit-overlay" "moonbit must lock only moonbit-overlay"

# `--update` updates all pins without filtering.
let update_dir = ($tmp | path join "go-update")
let update_res = (run-scaffold ["--update" "--dir" $update_dir "go"] --env-extra $base_env)
assert equal $update_res.exit_code 0 $"go --update failed: ($update_res.stderr)"
assert equal (open --raw $tack_log | lines | last) "update" "--update must invoke full tack update"

# 6. Bootstrap command (`-- <cmd>...`) runs in an EMPTY directory before files are copied and receives flags verbatim.
let boot_dir = ($tmp | path join "boot-proj")
let check_empty_bin = (make-fake-bin $fake_dir "check-empty" '
if [ -n "$(ls -A .)" ]; then
  echo "directory was not empty!" >&2
  exit 1
fi
printf "%s\n" "$@" > args.txt
printf "existing-ignore\n" > .gitignore
')
let boot_res = (run-scaffold ["--dir" $boot_dir "zig" "--" $check_empty_bin "--template" "demo" "--port" "3000" "--flag" "true" "--help"] --env-extra $base_env)
assert equal $boot_res.exit_code 0 $"bootstrap command failed: ($boot_res.stderr)"
assert equal (open --raw ($boot_dir | path join "args.txt") | lines) ["--template" "demo" "--port" "3000" "--flag" "true" "--help"] "flags after -- must pass verbatim"
assert (($boot_dir | path join "shell.nix") | path exists) "template files must be written after bootstrap succeeds"
let merged_ignore = (open --raw ($boot_dir | path join ".gitignore") | lines)
assert ("existing-ignore" in $merged_ignore) "bootstrap .gitignore entries must be preserved"
assert ("zig-out" in $merged_ignore) "template .gitignore entries must be merged"
assert (".zig-cache" in $merged_ignore) "template .gitignore entries must be merged"

# 7. Failing bootstrap command aborts without writing template files.
let fail_boot_dir = ($tmp | path join "fail-boot")
let fail_bin = (make-fake-bin $fake_dir "always-fail" 'exit 42')
let fail_res = (run-scaffold ["--dir" $fail_boot_dir "minimal" "--" $fail_bin] --env-extra $base_env)
assert ($fail_res.exit_code != 0) "failing bootstrap must fail scaffold"
assert (not (($fail_boot_dir | path join "shell.nix") | path exists)) "failed bootstrap must not leave template files"

# 8. Conflict protection refuses to overwrite existing files unless `--force` is given.
let conflict_res = (run-scaffold ["--dir" $minimal_dir "minimal"] --env-extra $base_env)
assert ($conflict_res.exit_code != 0) "re-initializing over existing files without --force must fail"
assert ($conflict_res.stderr | str contains "--force") "conflict message should advise --force"

let force_res = (run-scaffold ["--force" "--dir" $minimal_dir "minimal"] --env-extra $base_env)
assert equal $force_res.exit_code 0 $"--force overwrite failed: ($force_res.stderr)"

rm -rf $tmp
print "scaffold contract tests passed"
