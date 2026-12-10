{pkgs, ...}: let
  inherit (pkgs) lib;
  pinsOf = import ../../lib/pins.nix {inherit lib;};
  moduleNames = ["agents" "casks" "elio" "edith"];
  evaluate = inputs:
    pinsOf {
      pinsToml = {inherit inputs;};
      inherit moduleNames;
    };
in {
  cases = {
    accepts-core-follows-and-module-owned-pins = {
      protects = "pins belonging to core, follows aliases, or declared modules pass validation";
      expr = evaluate {
        core.nixpkgs.url = "github:nixos/nixpkgs";
        bun2nix.follows = "llm-agents/bun2nix";
        agents.llm-agents.url = "github:numtide/llm-agents.nix";
        casks.cask2nix.url = "github:glassesneo/cask2nix";
        elio.url = "github:elio-fm/elio";
      };
      expected = true;
    };
    rejects-unowned-pin = {
      protects = "a pin whose group or ungrouped name is neither core nor a declared module fails evaluation";
      expr =
        builtins.deepSeq (evaluate {
          typo.some-pin.url = "github:example/repo";
        })
        true;
      fails = true;
    };
  };
}
