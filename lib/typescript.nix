{
  lib,
  documented,
}: let
  oxlintConfig = ../.oxlintrc.json;

  tsconfigOf = pkgs: include:
    pkgs.writeText "tsconfig.json" (builtins.toJSON {
      compilerOptions = {
        target = "ES2024";
        module = "NodeNext";
        moduleResolution = "NodeNext";
        strict = true;
        noEmit = true;
        allowImportingTsExtensions = true;
        resolveJsonModule = true;
        skipLibCheck = true;
        types = ["node"];
      };
      inherit include;
    });

  nodeModules = {
    bun2nix,
    name,
    types,
  }:
    bun2nix.mkDerivation {
      pname = "${name}-node-modules";
      version = "0";
      src = lib.fileset.toSource {
        root = types;
        fileset = lib.fileset.unions [(types + "/package.json") (types + "/bun.lock")];
      };
      bunDeps = bun2nix.fetchBunDeps {bunNix = types + "/bun.nix";};
      buildPhase = "true";
      installPhase = ''
        mkdir -p "$out"
        cp package.json "$out/package.json"
        cp -r node_modules "$out/node_modules"
      '';
    };

  checkedSource = {
    pkgs,
    name,
    src,
    nodeModules,
    declarations ? [],
    extraCheckInputs ? [],
    checkCommand ? "",
  }:
    pkgs.stdenvNoCC.mkDerivation {
      pname = "${name}-src";
      version = "0";
      inherit src;
      dontUnpack = true;
      doCheck = true;
      nativeCheckInputs = [pkgs.nodejs pkgs.oxlint pkgs.tsgolint] ++ extraCheckInputs;
      buildPhase = "true";
      checkPhase = ''
        runHook preCheck
        cp -r "$src" src
        chmod -R u+w src
        ln -s ${nodeModules}/package.json package.json
        ln -s ${nodeModules}/node_modules node_modules
        mkdir declarations
        ${lib.concatMapStrings (file: ''
            ln -s ${file} declarations/${baseNameOf file}
          '')
          declarations}
        ln -s ${tsconfigOf pkgs (["src"] ++ lib.optional (declarations != []) "declarations")} tsconfig.json
        node node_modules/typescript/bin/tsc -p .
        oxlint --config ${oxlintConfig} --tsconfig tsconfig.json --deny-warnings src
        ${checkCommand}
        runHook postCheck
      '';
      installPhase = ''
        runHook preInstall
        cp -r src "$out"
        runHook postInstall
      '';
    };
in {
  nodeModules =
    documented {
      description = "Build a cached `node_modules` and `package.json` derivation from a Bun project's lockfile and `bun.nix`, shared across TypeScript builds that use the same types.";
      arguments = {
        bun2nix = "The `bun2nix` package for the target system.";
        name = "Name prefix for the derivation.";
        types = "Directory holding `package.json`, `bun.lock`, and `bun.nix`.";
      };
    }
    nodeModules;

  checkedSource =
    documented {
      description = "Package a TypeScript source directory whose `checkPhase` type-checks with `tsc`, lints with `oxlint`, and runs an optional check command against a prebuilt `nodeModules` derivation.";
      arguments = {
        pkgs = "Nixpkgs package set.";
        name = "Name prefix for the derivation.";
        src = "TypeScript source directory.";
        nodeModules = "Derivation produced by `mylib.typescript.nodeModules`.";
        declarations = "Optional list of ambient `.d.ts` files, such as types an application ships, that `tsc` reads and `oxlint` does not lint.";
        extraCheckInputs = "Optional list of additional `nativeCheckInputs` for `checkCommand`.";
        checkCommand = "Optional shell command run in `checkPhase` after `tsc` and `oxlint`, with `src/` and `node_modules/` in the working directory.";
      };
    }
    checkedSource;
}
