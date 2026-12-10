{
  pkgs,
  mylib,
  bun2nix,
  aiMop,
}: let
  nodeModules = mylib.typescript.nodeModules {
    inherit bun2nix;
    name = "edith";
    types = ./.;
  };
  src = pkgs.runCommandLocal "edith-src-tree" {} ''
    cp -r ${./src} "$out"
    chmod -R u+w "$out"
    mkdir "$out/ai-mop"
    cp ${aiMop}/providers.ts "$out/ai-mop/"
  '';
  checkedSrc = mylib.typescript.checkedSource {
    inherit pkgs src nodeModules;
    name = "edith";
    checkCommand = ''
      export HOME=$TMPDIR
      node --experimental-strip-types --disable-warning=ExperimentalWarning --test src/*.test.ts
    '';
  };
in
  pkgs.linkFarm "edith-0" {
    "lib/package.json" = ./package.json;
    "lib/node_modules" = "${nodeModules}/node_modules";
    "lib/src" = checkedSrc;
  }
