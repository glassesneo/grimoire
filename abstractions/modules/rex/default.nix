{
  delib,
  lib,
  mylib,
  ...
}:
delib.module ({
  cfg,
  myconfig,
  ...
}: {
  name = "rex";
  tests.fixture = ["exclusive" "skills"];
  meta.description = "Provide Rex, its CLI, shell completion, agent skill, and shared configuration file.";

  options = with delib; {
    enable = boolOption true;
    # Upstream Rex.app ships a dangling Sparkle.framework/XPCServices symlink;
    # leaving it untouched preserves the bundle's code signature.
    package = packageOption (myconfig.casks.packages.rex-app.overrideAttrs (_: {
      dontCheckForBrokenSymlinks = true;
    }));
  };

  hjem.always.options.rex.initLua = mylib.fragments.option;

  hjem.ifEnabled = {
    config,
    pkgs,
    ...
  }: let
    cli = "${cfg.package}/Applications/Rex.app/Contents/Helpers/Rex Server.rex/Contents/MacOS/rex";
    rexCli = pkgs.runCommand "rex-cli" {} ''
      mkdir -p "$out/bin" "$out/share/zsh/site-functions"
      ln -s ${lib.escapeShellArg cli} "$out/bin/rex"
      ${lib.escapeShellArg cli} completion zsh > "$out/share/zsh/site-functions/_rex"
    '';
  in {
    packages = [rexCli];

    skills.rex = ./skill;

    xdg.config.files."rex/init.lua" = {
      exclusive = true;
      text = mylib.fragments.render config.rex.initLua;
    };
  };
})
