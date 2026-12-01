{pkgs, ...}: let
  inherit (pkgs) lib;
  pinsOf = import ../../lib/pins.nix {inherit lib;};
  moduleTestInfo = {
    agents = {
      affectedChecks = ["module-pi"];
      tsRoots = [];
    };
    casks = {
      affectedChecks = [];
      tsRoots = [];
    };
    elio = {
      affectedChecks = ["module-elio"];
      tsRoots = [];
    };
    edith = {
      affectedChecks = ["module-edith"];
      tsRoots = ["abstractions/modules/agents/edith/src"];
    };
  };
  checkNames = ["bun-lock" "formatting" "module-edith" "module-elio" "module-pi" "outputs"];
  evaluate = inputs:
    pinsOf {
      pinsToml = {inherit inputs;};
      inherit moduleTestInfo checkNames;
    };
in {
  cases = {
    maps-module-owned-pins-and-leaves-core-global = {
      protects = "each module-owned pin maps to its owner's checks, a pin supplying bun2nix adds bun-lock and TypeScript module checks, and core or shared-follow pins stay unmapped so changes run every check";
      expr = evaluate {
        core.nixpkgs.url = "github:nixos/nixpkgs";
        bun2nix.follows = "llm-agents/bun2nix";
        shared-alias.follows = "elio/sub";
        agents.llm-agents.url = "github:numtide/llm-agents.nix";
        casks.cask2nix.url = "github:glassesneo/cask2nix";
        elio.url = "github:elio-fm/elio";
      };
      expected = {
        cask2nix = [];
        llm-agents = ["bun-lock" "module-edith" "module-pi"];
      };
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
