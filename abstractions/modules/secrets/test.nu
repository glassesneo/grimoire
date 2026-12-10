use std/assert

def main [age_bin: path, activate_bin: path] {
  let home = mktemp --directory | path expand
  try {
    let key = $home | path join key.txt
    let generated = ^($age_bin | path join age-keygen) -o $key | complete
    assert equal $generated.exit_code 0 $generated.stderr
    let recipient = open --raw $key | parse --regex '(?m)^# public key: (?<key>.+)$' | get 0.key
    let storage = $home | path join storage
    mkdir $storage
    let encrypted = 'dummy-forged-anchor' | ^($age_bin | path join age) -r $recipient -o ($storage | path join dummy.enc) | complete
    assert equal $encrypted.exit_code 0 $encrypted.stderr
    let generations = $home | path join generations
    let base_dir = $home | path join activated
    let published = $home | path join published
    let activation_manifest = $home | path join manifest.json
    {
      storage: $storage
      identityPaths: [$key]
      storagePath: $storage
      generationsDir: $generations
      generationsForUsersDir: $generations
      baseDir: $base_dir
      baseForUsersDir: $base_dir
      moduleSystem: 'hjem'
      activationMethod: 'symlink'
      usePlaceholders: false
      secrets: [
        {
          name: 'dummy'
          recipients: [$recipient]
          isIdentity: false
          placeholder: ''
          neededForUsers: false
          path: $published
          owner: '0'
          group: '20'
          mode: '0400'
          templateKey: 'dummy'
          isSymlink: true
          reloadUnits: []
          restartUnits: []
          generator: null
        }
      ]
      templates: []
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
