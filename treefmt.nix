# The repository's treefmt configuration, shared by `nix fmt`, the formatting
# check, and the commit hook.
{
  pkgs,
  treefmt-nix,
}:
treefmt-nix.lib.evalModule pkgs {
  projectRootFile = "flake.nix";
  settings.global.excludes = ["**/bun.nix" ".tack/default.nix"];
  programs = {
    alejandra.enable = true;
    deadnix.enable = true;
    statix = {
      enable = true;
      disabled-lints = ["repeated_keys"];
    };
    # Bun rewrites package.json.
    oxfmt = {
      enable = true;
      includes = ["*.ts" "*.tsx" "*.js" "*.jsx" "*.mjs" "*.cjs"];
    };
    just = {
      enable = true;
      indentation = "  ";
    };
    gofmt.enable = true;
  };
  # Lint fixes run before alejandra, which formats their rewrites.
  settings.formatter.statix.priority = 1;
  settings.formatter.deadnix.priority = 2;
  settings.formatter.alejandra.priority = 3;
  settings.formatter.crystal = {
    command = "${pkgs.crystal}/bin/crystal";
    options = ["tool" "format"];
    includes = ["*.cr"];
  };
  settings.formatter.luafmt = {
    command = "${pkgs.emmylua-formatter}/bin/luafmt";
    options = ["--write"];
    includes = ["*.lua"];
  };
}
