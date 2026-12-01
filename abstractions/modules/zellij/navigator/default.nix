{
  delib,
  inputs,
  lib,
  ...
}: let
  # Pinned instead of the release URL, which Zellij would fetch at run time.
  vim-zellij-navigator = inputs."vim-zellij-navigator.wasm";
in
  delib.module {
    name = "zellij.navigator";
    tests.fixture = ["zellij"];
    meta.description = "Move focus across Zellij panes through vim-zellij-navigator, which leaves the keys to Neovim when it runs in the focused pane.";

    options.enable = delib.boolOption true;

    # Every call repeats the configuration: the plugin keeps the one it was
    # first loaded with.
    myconfig.ifEnabled = {
      zellij.keybinds.shared = lib.mapAttrs' (key: direction:
        lib.nameValuePair "Alt ${key}" [
          {
            MessagePlugin = {
              args = ["file:${vim-zellij-navigator}"];
              children = {
                name = "move_focus";
                payload = direction;
                move_mod = "alt";
              };
            };
          }
        ]) {
        h = "left";
        j = "down";
        k = "up";
        l = "right";
      };
    };

    # Zellij keys permissions by the plugin's path. An attribute name cannot
    # carry string context; the keybindings keep the dependency.
    hjem.ifEnabled = {
      zellij.pluginPermissions.${builtins.unsafeDiscardStringContext "${vim-zellij-navigator}"} = [
        "WriteToStdin"
        "ChangeApplicationState"
        "ReadApplicationState"
      ];
    };
  }
