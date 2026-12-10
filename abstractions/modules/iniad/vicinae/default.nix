{
  delib,
  lib,
  ...
}: let
  scriptCommand = pkgs: {
    name,
    title,
    mode,
    icon,
    keywords,
    argument1 ? null,
    command,
  }:
    pkgs.writeScript name (lib.concatStringsSep "\n" (
      [
        "#!/bin/sh"
        "# @vicinae.schemaVersion 1"
        "# @vicinae.title ${title}"
        "# @vicinae.mode ${mode}"
        "# @vicinae.icon ${icon}"
        "# @vicinae.packageName INIAD"
        "# @vicinae.keywords ${builtins.toJSON keywords}"
      ]
      ++ lib.optional (argument1 != null) "# @vicinae.argument1 ${builtins.toJSON argument1}"
      ++ [
        "set -eu"
        command
        ""
      ]
    ));
in
  delib.module ({myconfig, ...}: {
    name = "iniad.vicinae";
    meta.description = "Register Vicinae Script Commands for INIAD locker and room sensor queries.";

    options.enable =
      delib.defaultText
      (delib.boolOption myconfig.vicinae.enable)
      (lib.literalExpression "myconfig.vicinae.enable");

    constraints.ifEnabled = [
      {
        assertion = myconfig.vicinae.enable;
        message = "iniad.vicinae.enable = true requires vicinae.enable = true";
      }
    ];

    hjem.ifEnabled = {
      config,
      pkgs,
      ...
    }: let
      iniad = lib.escapeShellArg config.iniad.executable;
      entry = spec: {
        exclusive = true;
        source = scriptCommand pkgs spec;
      };
    in {
      xdg.data.files = {
        "vicinae/scripts/iniad-locker-open.sh" = entry {
          name = "iniad-locker-open.sh";
          title = "Open INIAD Locker";
          mode = "compact";
          icon = "🔓";
          keywords = ["iniad" "locker" "open" "unlock"];
          command = "exec ${iniad} locker open";
        };
        "vicinae/scripts/iniad-locker-status.sh" = entry {
          name = "iniad-locker-status.sh";
          title = "INIAD Locker Status";
          mode = "compact";
          icon = "🗄️";
          keywords = ["iniad" "locker" "status"];
          command = "exec ${iniad} locker status";
        };
        "vicinae/scripts/iniad-room-status.sh" = entry {
          name = "iniad-room-status.sh";
          title = "INIAD Room Status";
          mode = "fullOutput";
          icon = "🌡️";
          keywords = ["iniad" "room" "sensor" "temperature"];
          argument1 = {
            type = "text";
            placeholder = "Room number (e.g. 3201)";
          };
          command = ''exec ${iniad} room status "$1"'';
        };
      };
    };
  })
