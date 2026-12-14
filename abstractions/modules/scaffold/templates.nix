{
  pkgs,
  lib,
  tack,
  nixpkgsMeta,
  treefmtMeta,
}: let
  nixpkgsUrl = "github:nixos/nixpkgs/nixpkgs-unstable";
  treefmtUrl = "github:numtide/treefmt-nix";

  tackEnvrc = ''
    watch_file treefmt.nix .tack/default.nix .tack/pins.toml .tack/pins.lock.json
    use nix
  '';

  flakeEnvrc = ''
    use flake
  '';

  mkTackPinsToml = {
    extraFollows ? {},
    extraInputs ? {},
  }: let
    allFollowLines =
      [''nixpkgs = ["nixpkgs-lib"]'']
      ++ lib.mapAttrsToList (name: target: "${name} = ${builtins.toJSON target}") extraFollows;
    extraInputBlocks =
      lib.mapAttrsToList (name: url: ''
        [inputs.${name}]
        url = ${builtins.toJSON url}
      '')
      extraInputs;
  in
    lib.concatStringsSep "\n" (
      [
        ''
          [tack]
          recomposable = true

          [all_follow]
          ${lib.concatStringsSep "\n" allFollowLines}

          [inputs.nixpkgs]
          url = ${builtins.toJSON nixpkgsUrl}

          [inputs.treefmt-nix]
          url = ${builtins.toJSON treefmtUrl}
        ''
      ]
      ++ extraInputBlocks
    );

  tackSeedLock = {
    "$declared" = {
      nixpkgs = nixpkgsUrl;
      treefmt-nix = treefmtUrl;
    };
    nixpkgs = {
      inherit (nixpkgsMeta) type owner repo rev narHash lastModified;
      public = true;
    };
    treefmt-nix = {
      inherit (treefmtMeta) type owner repo rev narHash lastModified;
      public = true;
    };
  };

  flakeSeedLock = {
    nodes = {
      nixpkgs = {
        locked = {
          inherit (nixpkgsMeta) lastModified narHash owner repo rev type;
        };
        original = {
          owner = "nixos";
          ref = "nixpkgs-unstable";
          repo = "nixpkgs";
          type = "github";
        };
      };
      root = {
        inputs = {
          nixpkgs = "nixpkgs";
          treefmt-nix = "treefmt-nix";
        };
      };
      treefmt-nix = {
        inputs.nixpkgs = ["nixpkgs"];
        locked = {
          inherit (treefmtMeta) lastModified narHash owner repo rev type;
        };
        original = {
          owner = "numtide";
          repo = "treefmt-nix";
          type = "github";
        };
      };
    };
    root = "root";
    version = 7;
  };

  templates = {
    minimal = {
      kind = "tack";
      description = "Minimal tack environment with Nix treefmt (alejandra, deadnix, statix)";
      dir = ./templates/minimal;
    };
    minimal-flake = {
      kind = "flake";
      description = "Minimal pure Nix Flake with devShell and Nix treefmt";
      dir = ./templates/minimal-flake;
    };
    go = {
      kind = "tack";
      description = "Go environment (go, gopls, delve, golangci-lint, goimports, gofumpt)";
      dir = ./templates/go;
    };
    zig = {
      kind = "tack";
      description = "Zig environment (zig-flake latest stable, ZLS, lldb, zig fmt)";
      dir = ./templates/zig;
      extraInputs.zig-flake = "github:silversquirl/zig-flake";
      gitignore = [
        "zig-out"
        ".zig-cache"
      ];
    };
    moonbit = {
      kind = "tack";
      description = "MoonBit environment (moonbit-overlay latest, moon lsp, moon fmt)";
      dir = ./templates/moonbit;
      extraFollows.treefmt-nix = "treefmt-nix";
      extraInputs.moonbit-overlay = "github:moonbit-community/moonbit-overlay";
      gitignore = [
        "_build/"
        ".mooncakes/"
      ];
    };
  };

  manifest =
    lib.mapAttrs (_: spec: {
      inherit (spec) kind description;
      extraPins = builtins.attrNames (spec.extraInputs or {});
    })
    templates;

  tackSeedJson = pkgs.writeText "scaffold-tack-seed.json" (builtins.toJSON tackSeedLock);
  flakeSeedJson = pkgs.writeText "scaffold-flake-seed.json" (builtins.toJSON flakeSeedLock);
  manifestJson = pkgs.writeText "scaffold-manifest.json" (builtins.toJSON manifest);

  installTemplate = name: spec:
    if spec.kind == "tack"
    then let
      pinsToml = pkgs.writeText "scaffold-${name}-pins.toml" (mkTackPinsToml {
        extraFollows = spec.extraFollows or {};
        extraInputs = spec.extraInputs or {};
      });
      gitignore =
        lib.optionalString ((spec.gitignore or []) != [])
        (pkgs.writeText "scaffold-${name}-gitignore" (lib.concatLines spec.gitignore));
    in ''
      common="$out/templates/${name}/common"
      flake="$out/templates/${name}/flake"
      mkdir -p "$common/.tack" "$flake"
      cp "$resolver_dir/.tack/default.nix" "$common/.tack/default.nix"
      cp "$resolver_dir/.tack/.gitignore" "$common/.tack/.gitignore"
      cp ${pinsToml} "$common/.tack/pins.toml"
      jq . ${tackSeedJson} > "$common/.tack/pins.lock.json"
      cp ${spec.dir + "/shell.nix"} "$common/shell.nix"
      cp ${spec.dir + "/treefmt.nix"} "$common/treefmt.nix"
      cp ${pkgs.writeText "scaffold-tack-envrc" tackEnvrc} "$common/.envrc"
      ${lib.optionalString (gitignore != "") ''
        cp ${gitignore} "$common/.gitignore"
      ''}
      cp ${spec.dir + "/flake.nix"} "$flake/flake.nix"
    ''
    else ''
      common="$out/templates/${name}/common"
      mkdir -p "$common"
      cp ${spec.dir + "/flake.nix"} "$common/flake.nix"
      jq . ${flakeSeedJson} > "$common/flake.lock"
      cp ${pkgs.writeText "scaffold-flake-envrc" flakeEnvrc} "$common/.envrc"
    '';
in
  pkgs.runCommand "scaffold-templates" {
    nativeBuildInputs = [tack pkgs.jq];
  } ''
    export HOME="$TMPDIR/home"
    resolver_dir="$TMPDIR/resolver"
    mkdir -p "$HOME" "$resolver_dir"
    (cd "$resolver_dir" && tack init >/dev/null)

    mkdir -p "$out/templates"
    jq . ${manifestJson} > "$out/manifest.json"

    ${lib.concatStringsSep "\n" (lib.mapAttrsToList installTemplate templates)}
  ''
