{
  delib,
  lib,
  ...
}:
delib.module ({myconfig, ...}: {
  name = "git";
  tests.fixture = ["exclusive" "ssh" "zsh.interactive.zabrze"];
  meta.description = "Provide Git and configure the user's Git environment.";

  options.enable = delib.boolOption true;

  hjem.always = {pkgs, ...}: {
    options.git = {
      settings = lib.mkOption {
        inherit (pkgs.formats.gitIni {listsAsDuplicateKeys = true;}) type;
        default = {};
        description = "Settings written to the user's Git configuration file.";
      };
      includes = lib.mkOption {
        type = lib.types.attrsOf lib.types.str;
        default = {};
        description = "Files included under an `includeIf` condition, written after `settings` so that their values take precedence.";
      };
      signingPrincipals = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [];
        description = "Principal patterns the user's signing key is trusted for when Git verifies SSH signatures.";
      };
      ignore = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [];
        description = "Patterns of the user's global Git ignore file.";
      };
    };
  };

  hjem.ifEnabled = {
    config,
    pkgs,
    ...
  }: {
    packages = [
      pkgs.git
      pkgs.git-lfs
    ];

    assertions = [
      {
        assertion = !(config.git.settings ? includeIf);
        message = "git.settings.includeIf is written before the sections it should override; declare it in git.includes";
      }
    ];

    git.signingPrincipals = [myconfig.identity.email];

    git.ignore = [
      ".agents"
      ".DS_Store"
      ".direnv"
      ".envrc"
      "var/"
      "*~"
      "*.swp"
    ];

    git.settings = {
      user = {
        name = myconfig.identity.handleName;
        email = myconfig.identity.email;
        useConfigOnly = true;
        signingkey = "key::${myconfig.ssh.keys.signing.publicKey}";
      };
      commit = {
        verbose = true;
        template = "${./gitmsg}";
        gpgsign = true;
      };
      tag.gpgsign = true;
      gpg.format = "ssh";
      gpg.ssh.allowedSignersFile = "${pkgs.writeText "allowed-signers" "${lib.concatStringsSep "," config.git.signingPrincipals} ${myconfig.ssh.keys.signing.publicKey}\n"}";
      merge.conflictStyle = "zdiff3";
      rerere.enabled = true;
      push.default = "nothing";
      init.defaultBranch = "main";
      diff = {
        tool = "difftastic";
        external = "${pkgs.difftastic}/bin/difft";
      };
      difftool.difftastic.cmd = "${pkgs.difftastic}/bin/difft \"$LOCAL\" \"$REMOTE\"";
      core = {
        excludesFile = "${pkgs.writeText "git-ignore" (lib.concatLines config.git.ignore)}";
        fsmonitor = true;
        untrackedCache = true;
      };
      fetch = {
        parallel = 0;
        writeCommitGraph = true;
      };
      gc.writeCommitGraph = true;
      filter.lfs = {
        clean = "git-lfs clean -- %f";
        smudge = "git-lfs smudge -- %f";
        process = "git-lfs filter-process";
        required = true;
      };
    };

    xdg.config.files."git/config" = {
      exclusive = true;
      # Git lets the last value read win, and toGitINI orders sections
      # alphabetically, so includes go after every section.
      text =
        lib.generators.toGitINI config.git.settings
        + lib.generators.toGitINI {
          includeIf = lib.mapAttrs (_: path: {inherit path;}) config.git.includes;
        };
    };

    zsh.zabrze.snippets = {
      "git status" = {
        trigger = "gs";
        snippet = "git status --short --branch";
      };
      "git add" = {
        trigger = "ga";
        snippet = "git add";
      };
      "git add -A" = {
        trigger = "gaa";
        snippet = "git add -A";
      };
      "git commit" = {
        trigger = "gc";
        snippet = "git commit";
      };
      "git diff" = {
        trigger = "gd";
        snippet = "git diff";
      };
      "git diff --cached" = {
        trigger = "gdc";
        snippet = "git diff --cached";
      };
      "git diff --stat" = {
        trigger = "gds";
        snippet = "git diff --stat";
      };
      "git diff --cached --stat" = {
        trigger = "gdcs";
        snippet = "git diff --cached --stat";
      };
      "git diff --stat --cached" = {
        trigger = "gdsc";
        snippet = "git diff --stat --cached";
      };
      "git log" = {
        trigger = "gl";
        snippet = "git log --graph --decorate";
      };
      "git log graph" = {
        trigger = "glg";
        snippet = "git log --oneline --graph --decorate -n 20";
      };
      "git push --force-with-lease" = {
        trigger = "-f";
        snippet = "--force-with-lease";
        global = true;
        context = ''^git\s+push\s'';
      };
    };
  };
})
