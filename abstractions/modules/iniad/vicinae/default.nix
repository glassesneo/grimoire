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
    tests.fixture = ["app-identity" "exclusive" "iniad" "vicinae"];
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

    tests.cases = {
      lib,
      pkgs,
      ...
    }: let
      vicinaeScripts = result:
        lib.filterAttrs (name: _: lib.hasPrefix "vicinae/scripts/" name) result.options.xdg.data.files.value;
    in {
      requires-vicinae = {
        protects = "enabling iniad.vicinae without Vicinae fails the constraint";
        host.myconfig.ifEnabled.iniad = {
          enable = true;
          vicinae.enable = true;
        };
        fails = "iniad.vicinae.enable = true requires vicinae.enable = true";
      };
      disabled-without-vicinae = {
        protects = "enabling iniad on a host without Vicinae leaves iniad.vicinae disabled and deploys no script commands";
        host.myconfig.ifEnabled.iniad.enable = true;
        expr = result: builtins.attrNames (vicinaeScripts result);
        expected = [];
      };
      script-commands = {
        protects = "deployed Vicinae script commands conform to Vicinae's header grammar, exclude destructive IC card mutations, and forward arguments to iniad";
        host.myconfig.ifEnabled = {
          roles.launcher.enable = true;
          iniad = {
            enable = true;
            package = pkgs.writeShellScriptBin "iniad" ''
              printf '%s|%s|%s\n' "$INIAD_ID_FILE" "$INIAD_PASSWORD_FILE" "$*"
            '';
          };
        };
        build = result: let
          files = vicinaeScripts result;
          names = builtins.attrNames files;
          idPath = result.options.security.nix-secrets.secrets.value.iniad-id.path;
          pwPath = result.options.security.nix-secrets.secrets.value.iniad-password.path;
          checks = lib.concatStringsSep "\n" (lib.mapAttrsToList (rel: file: ''
              script=${lib.escapeShellArg (toString file.source)}
              test -x "$script"
              test "$(head -n 1 "$script")" = "#!/bin/sh"
              if grep -Eq '^# @(raycast\.|vicinae\.[A-Za-z0-9]+[[:space:]]*=)' "$script"; then
                echo "invalid header syntax in ${rel}" >&2
                exit 1
              fi
              grep -qx '# @vicinae.schemaVersion 1' "$script"
              grep -qE '^# @vicinae\.title .+' "$script"
              grep -qE '^# @vicinae\.mode (compact|fullOutput|inline|silent|terminal)$' "$script"
              sed -n 's/^# @vicinae\.keywords //p' "$script" | jq -e 'type == "array" and length > 0' >/dev/null
              if grep -q '^# @vicinae\.argument1 ' "$script"; then
                sed -n 's/^# @vicinae\.argument1 //p' "$script" | jq -e '.type == "text" and (.placeholder | length > 0)' >/dev/null
              fi
            '')
            files);
        in
          assert names
          == [
            "vicinae/scripts/iniad-locker-open.sh"
            "vicinae/scripts/iniad-locker-status.sh"
            "vicinae/scripts/iniad-room-status.sh"
          ];
            pkgs.runCommand "iniad-vicinae-scripts" {nativeBuildInputs = [pkgs.jq];} ''
              ${checks}
              open_out=$(${files."vicinae/scripts/iniad-locker-open.sh".source})
              test "$open_out" = "${idPath}|${pwPath}|locker open"
              room_out=$(${files."vicinae/scripts/iniad-room-status.sh".source} 3201)
              test "$room_out" = "${idPath}|${pwPath}|room status 3201"
              touch "$out"
            '';
      };
    };
  })
