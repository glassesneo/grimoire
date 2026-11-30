{
  _7zz,
  cpio,
  lib,
  pbzx,
  pname,
  source,
  stdenvNoCC,
  xar,
}:
stdenvNoCC.mkDerivation {
  inherit pname;
  version = "latest";

  src = source;
  dontUnpack = true;

  nativeBuildInputs = [
    _7zz
    cpio
    pbzx
    xar
  ];

  buildPhase = ''
    runHook preBuild
    mkdir -p work pkg payload
    7zz x "$src" -owork -y >/dev/null
    pkg_file=$(find work -name '*.pkg' | head -n 1)
    test -n "$pkg_file"
    (cd pkg && xar -xf "$PWD/../$pkg_file")
    for p in $(find pkg -name Payload); do
      if [ "$(head -c 4 "$p" | tr -d '\0')" = "pbzx" ]; then
        (cd payload && pbzx -n "$PWD/../$p" | cpio -idmu --quiet)
      else
        (cd payload && gzip -dc "$PWD/../$p" | cpio -idmu --quiet)
      fi
    done
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    mkdir -p "$out/share/fonts"
    find payload \( -name '*.otf' -o -name '*.ttf' -o -name '*.ttc' -o -name '*.otc' \) -exec cp {} "$out/share/fonts/" \;
    test -n "$(ls -A "$out/share/fonts")"
    runHook postInstall
  '';

  meta.platforms = lib.platforms.darwin;
}
