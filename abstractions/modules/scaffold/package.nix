{
  pkgs,
  lib,
  tack,
  nixpkgsMeta,
  treefmtMeta,
}: let
  templatesData = import ./templates.nix {
    inherit pkgs lib tack nixpkgsMeta treefmtMeta;
  };
in
  pkgs.stdenvNoCC.mkDerivation {
    pname = "scaffold";
    version = "0";

    src = lib.fileset.toSource {
      root = ./.;
      fileset = lib.fileset.unions [
        ./scaffold.nu
        ./test.nu
      ];
    };

    nativeBuildInputs = [pkgs.makeWrapper];
    doCheck = true;
    nativeCheckInputs = [pkgs.nushell pkgs.coreutils];

    buildPhase = ''
      runHook preBuild
      mkdir -p build/bin
      cp scaffold.nu build/scaffold.nu
      makeWrapper ${lib.getExe pkgs.nushell} build/bin/scaffold \
        --add-flags "--no-config-file" \
        --add-flags "$PWD/build/scaffold.nu" \
        --set-default SCAFFOLD_DATA ${templatesData} \
        --set-default SCAFFOLD_TACK ${lib.getExe tack} \
        --suffix PATH : ${lib.makeBinPath [pkgs.coreutils]}
      runHook postBuild
    '';

    checkPhase = ''
      runHook preCheck
      export HOME="$TMPDIR/home"
      mkdir -p "$HOME"
      export SCAFFOLD_BIN="$PWD/build/bin/scaffold"
      export EXPECTED_NIXPKGS_REV=${lib.escapeShellArg nixpkgsMeta.rev}
      export EXPECTED_TREEFMT_REV=${lib.escapeShellArg treefmtMeta.rev}
      nu --no-config-file test.nu
      runHook postCheck
    '';

    installPhase = ''
      runHook preInstall
      mkdir -p "$out/bin" "$out/share/scaffold"
      cp scaffold.nu "$out/share/scaffold/scaffold.nu"
      cp -r ${templatesData}/. "$out/share/scaffold/"
      makeWrapper ${lib.getExe pkgs.nushell} "$out/bin/scaffold" \
        --add-flags "--no-config-file" \
        --add-flags "$out/share/scaffold/scaffold.nu" \
        --set-default SCAFFOLD_DATA "$out/share/scaffold" \
        --set-default SCAFFOLD_TACK ${lib.getExe tack} \
        --suffix PATH : ${lib.makeBinPath [pkgs.coreutils]}
      runHook postInstall
    '';

    meta.mainProgram = "scaffold";
  }
