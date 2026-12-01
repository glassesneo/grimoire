use std/assert
use ../../scripts/checks.nu [changed-pins select-checks]

def main [] {
  assert equal (changed-pins {
    a: {rev: '1'}
    b: {rev: '2'}
    '$declared': {a: 'github:x/a', b: 'github:x/b'}
  } {
    a: {rev: '1'}
    b: {rev: '3'}
    c: {rev: '4'}
    '$declared': {a: 'github:y/a', b: 'github:x/b', c: 'github:x/c'}
  }) [a b c]

  let metadata = {
    moduleRoots: [
      {name: parent, directory: abstractions/modules/a, affectedChecks: [module-a module-b]}
      {name: child, directory: abstractions/modules/a/child, affectedChecks: [module-child]}
      {name: empty, directory: abstractions/modules/empty, affectedChecks: []}
    ]
    directoryChecks: [{name: external, directory: checks/external} {name: mechanism, directory: tests/mechanism}]
    hostChecks: [{name: host-a-darwin, directory: abstractions/hosts/a} {name: host-a-hjem, directory: abstractions/hosts/a}]
    pinChecks: {owned: [module-child], silent: []}
    checkNames: [module-a module-b module-child bun-lock external mechanism host-a-darwin host-a-hjem formatting]
  }
  let all = [bun-lock external host-a-darwin host-a-hjem mechanism module-a module-b module-child]
  for case in [
    {path: abstractions/modules/a/file, expected: [module-a module-b]}
    {path: abstractions/modules/a/child/file, expected: [module-child]}
    {path: abstractions/modules/a/child/bun.lock, expected: [bun-lock module-child]}
    {path: abstractions/modules/empty/package.json, expected: [bun-lock]}
    {path: abstractions/modules/ab/file, expected: $all}
    {path: abstractions/modules/empty/file, expected: []}
    {path: checks/external/default.nix, expected: [external]}
    {path: checks/unsupported/default.nix, expected: []}
    {path: checks/root-file.nix, expected: $all}
    {path: tests/mechanism/default.nix, expected: [mechanism]}
    {path: tests/unsupported/default.nix, expected: []}
    {path: tests/root-file.nix, expected: $all}
    {path: abstractions/hosts/a/default.nix, expected: [host-a-darwin host-a-hjem]}
    {path: abstractions/hosts/a-other/default.nix, expected: []}
    {path: abstractions/hosts/host/default.nix, expected: []}
    {path: docs/guide.md, expected: []}
    {path: .agents/design.md, expected: []}
    {path: .agents/config.json, expected: $all}
    {path: README.org, expected: []}
    {path: AGENTS.md, expected: []}
    {path: scripts/tool.nu, expected: $all}
    {path: unknown, expected: $all}
  ] {
    assert equal (select-checks $metadata [{status: M, path: $case.path}]) $case.expected
  }
  for path in [.tack/default.nix .tack/pins.toml .tack/pins.lock.json adapters/a extensions/a lib/a scripts/a just/a git-hooks.nix justfile flake.nix .oxlintrc.json checks/default.nix] {
    assert equal (select-checks $metadata [{status: M, path: $path}]) $all
  }
  assert equal (select-checks $metadata [{status: M, path: .tack/pins.lock.json, pins: [owned]}]) [module-child]
  assert equal (select-checks $metadata [{status: M, path: .tack/pins.lock.json, pins: [silent]}]) []
  assert equal (select-checks $metadata [{status: M, path: .tack/pins.lock.json, pins: [owned core-pin]}]) $all
  assert equal (select-checks $metadata [{status: A, path: .tack/pins.lock.json, pins: [owned]}]) $all
  for status in [A D] {
    assert equal (select-checks $metadata [{status: $status, path: checks/unknown/default.nix}]) $all
    assert equal (select-checks $metadata [{status: $status, path: tests/unknown/default.nix}]) $all
    assert equal (select-checks $metadata [{status: $status, path: abstractions/modules/a/default.nix}]) $all
  }
  assert equal (select-checks $metadata [{status: M, path: abstractions/modules/a/default.nix}]) [module-a module-b]
  assert equal (select-checks $metadata [{status: M, path: abstractions/modules/a/file} {status: M, path: abstractions/modules/a/child/file}]) [module-a module-b module-child]
  assert equal (select-checks $metadata []) []
  let unavailable = $metadata | update directoryChecks [{name: absent, directory: checks/external}]
  assert equal (select-checks $unavailable [{status: M, path: checks/external/a}]) []
}
