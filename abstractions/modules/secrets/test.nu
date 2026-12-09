use std/assert

def main [manifest_path: path, probe: path, activate_bin: path] {
  let manifest = open $manifest_path

  let home = mktemp --directory | path expand
  try {
    let key = $home | path join key.txt
    let generated = ^($probe | path join keygen) -o $key | complete
    assert equal $generated.exit_code 0 $generated.stderr
    let recipient = open --raw $key | parse --regex '(?m)^# public key: (?<key>.+)$' | get 0.key
    let storage = $home | path join storage
    mkdir $storage
    let encrypted = 'dummy-forged-anchor' | ^($probe | path join age) -r $recipient -o ($storage | path join dummy.enc) | complete
    assert equal $encrypted.exit_code 0 $encrypted.stderr
    let generations = $home | path join generations
    let published = $home | path join published
    let activation_manifest = $home | path join manifest.json
    $manifest | merge {
      storage: $storage
      identityPaths: [$key]
      generationsDir: $generations
      secrets: [($manifest.secrets.0 | merge {path: $published})]
    } | to json | save $activation_manifest

    mkdir $generations
    let anchor = $generations | path join nix-secrets-anchor
    touch $anchor
    let native = ^/sbin/mount | complete
    assert equal $native.exit_code 0 $native.stderr
    let forged = with-env {PATH: '/usr/bin:/bin:/usr/sbin:/sbin'} {
      ^$activate_bin $activation_manifest --needed-for-users false | complete
    }
    assert not equal $forged.exit_code 0
    assert str contains $forged.stderr 'Refusing nonempty directory without a verified RAM mount'
    assert equal (ls --all $generations | get name) [$anchor]
    assert (not ($published | path exists))
  } finally {
    rm --recursive --permanent $home
  }
}
