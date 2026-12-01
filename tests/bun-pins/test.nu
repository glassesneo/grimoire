use std/assert
use ../../scripts/bun.nu rewrite-manifest

def main [] {
  let manifest = {
    name: sample
    dependencies: {'@scope/a': '1.7.0', keep: '2.0.0'}
    devDependencies: {'@scope/b': '1.7.0', typescript: '5.9.3'}
  }
  assert equal (rewrite-manifest 'mod/package.json' $manifest {'@scope/*': '1.8.0', typescript: '6.0.0'}) {
    name: sample
    dependencies: {'@scope/a': '1.8.0', keep: '2.0.0'}
    devDependencies: {'@scope/b': '1.8.0', typescript: '6.0.0'}
  }
  assert error { rewrite-manifest 'mod/package.json' $manifest {'@missing/*': '1.0.0'} }
}
