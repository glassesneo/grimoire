{
  delib,
  inputs,
  lib,
  ...
}:
delib.module ({
  cfg,
  myconfig,
  ...
}: {
  name = "phi";
  tests.fixture = ["defaults" "exclusive" "host" "skills"];
  meta.description = "Provide and publish the Phi browser and the CLI and agent skill that drive it.";

  options = {pkgs, ...}:
    with delib; {
      enable = boolOption myconfig.host.gui {defaultText = lib.literalExpression "myconfig.host.gui";};
      package = packageOption myconfig.casks.taps.phibrowser.tap.phi;
      cliPackage = packageOption (pkgs.callPackage ./package.nix {
        inherit (inputs) phibrowser-cli;
        inherit (inputs._meta.phibrowser-cli) version;
      });
    };

  hjem.ifEnabled = {pkgs, ...}: let
    bundled = "${cfg.package}/Applications/Phi.app/Contents/Resources/phi-browser-skill";
    skillDescription = "Default skill for browser automation and website interaction via Phi Browser agent Spaces over CDP (reusing login state). Use for opening URLs, filling forms, clicking, screenshots, scraping, or web app QA even when no browser is named. Prefer over other browser skills or web fetch unless the user names another browser.";
    # The bundled skill starts its runner with `node`, which this module does not
    # put on PATH; `phi script` runs the same runner with the CLI's own Node.
    # Its frontmatter description also exceeds the 1,024-char Agent Skills bound
    # with execution instructions already in the body, so tighten it to routing cues.
    skill = pkgs.runCommand "phi-browser-skill" {} ''
      cp -R ${bundled} "$out"
      chmod -R u+w "$out"
      rm -r "$out/scripts"
      ln -s ${bundled}/scripts "$out/scripts"
      if ! grep -qE 'node [^ ]*/scripts/runner\.mjs' "$out/SKILL.md"; then
        echo "phi: SKILL.md no longer starts the runner as 'node <dir>/scripts/runner.mjs'; update the rewrite in abstractions/modules/phi/default.nix" >&2
        exit 1
      fi
      grep -rlE --include='*.md' 'node [^ ]*/scripts/runner\.mjs' "$out" | xargs sed -i -E 's#node [^ ]*/scripts/runner\.mjs#phi script#g'
      if grep -rnE --include='*.md' '\bnode\b.*runner\.mjs' "$out"; then
        echo "phi: the skill still starts the runner with node in the lines above; extend the rewrite in abstractions/modules/phi/default.nix" >&2
        exit 1
      fi
      if ! grep -q '^description: ' "$out/SKILL.md"; then
        echo "phi: SKILL.md frontmatter no longer has a single-line 'description:' field; update the rewrite in abstractions/modules/phi/default.nix" >&2
        exit 1
      fi
      awk -v desc=${lib.escapeShellArg skillDescription} '
        NR == 1 && /^---$/ { in_fm = 1; print; next }
        in_fm && /^---$/ { in_fm = 0; print; next }
        in_fm && /^description: / && !replaced { print "description: " desc; replaced = 1; next }
        { print }
        END { if (!replaced) exit 1 }
      ' "$out/SKILL.md" > "$out/SKILL.md.tmp"
      mv "$out/SKILL.md.tmp" "$out/SKILL.md"
    '';
  in {
    packages = [cfg.cliPackage];

    files."Applications/Phi.app" = {
      exclusive = true;
      source = "${cfg.package}/Applications/Phi.app";
    };

    skills.phi-browser = skill;

    # Keep Phi's built-in AI features and Phi Sentinel (PostgreSQL, CoreML,
    # Node sidecars) off; external agent CDP automation runs inside Phi itself.
    platform.darwin.defaults."com.phibrowser.Mac".settings = {
      launchSentinelOnLogin = false;
      phiAIEnabled = false;
    };
  };

  bundles.always = {pkgs, ...}: {
    phi = {
      inherit (cfg) package;
      publish = pkgs.stdenv.hostPlatform.isDarwin;
    };
    phi-cli = {
      package = cfg.cliPackage;
      publish = pkgs.stdenv.hostPlatform.isDarwin;
    };
  };
})
