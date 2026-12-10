{
  delib,
  mylib,
  ...
}:
delib.module {
  name = "defaults";
  meta.description = "Declare the current user's preferences and reconcile them with the platform's preferences store.";

  hjem.always = {
    config,
    lib,
    pkgs,
    ...
  }: let
    inherit (lib) mkOption types;
    inherit (mylib) plist;
    relaunchedProcesses = ["ControlCenter" "Dock" "Finder" "NotificationCenter" "SystemUIServer" "WindowManager"];
    domain = types.submodule {
      options = {
        settings = mkOption {
          type = types.attrsOf types.anything;
          default = {};
          description = "Values of the domain; each leaf of a nested attribute set is declared at its key path, leaving undeclared keys of the dictionaries along it in place, and a list or other value is written whole.";
        };
        onChange = {
          restartProcesses = mkOption {
            type = types.listOf (types.enum relaunchedProcesses);
            default = [];
            description = "System processes that launchd relaunches, killed so that they read the new values.";
          };
          activateSettings = mkOption {
            type = types.bool;
            default = false;
            description = "Whether to run `activateSettings -u`, which applies some system settings, such as keyboard shortcuts, without logging out.";
          };
          restartServices = mkOption {
            type = types.listOf types.str;
            default = [];
            description = "Names of `userServices` to restart.";
          };
        };
      };
    };
    declared = config.platform.darwin.defaults;
    safeDomain = name: builtins.match "[A-Za-z0-9][A-Za-z0-9._-]*" name != null;
    leaves = path: value:
      if builtins.isAttrs value && !plist.isData value
      then lib.concatLists (lib.mapAttrsToList (key: leaves (path ++ [key])) value)
      else [{inherit path value;}];
    domainProblems = name: entry:
      lib.optional (!safeDomain name) "${name}: invalid domain name"
      ++ lib.concatMap ({
        path,
        value,
      }: let
        at = "${name} ${builtins.toJSON path}";
      in
        if lib.any (key: key == "" || !plist.xmlString key) path
        then ["${name}: invalid key in ${builtins.toJSON path}"]
        else if !plist.validValue value
        then ["${at}: unsupported plist value"]
        else if !plist.validXml value
        then ["${at}: XML control characters in plist keys or strings"]
        else [])
      (leaves [] entry.settings)
      ++ map (service: "${name}: unknown service ${service}")
      (lib.filter (service: !(config.userServices ? ${service})) entry.onChange.restartServices)
      ++ map (service: "${name}: ${service} is an internal service, which runs nothing to restart")
      (lib.filter (service: (config.userServices.${service}.type or "") == "internal") entry.onChange.restartServices);
    names = map lib.toLower (builtins.attrNames declared);
    problems =
      lib.concatLists (lib.mapAttrsToList domainProblems declared)
      ++ lib.optional (builtins.length names != builtins.length (lib.unique names)) "duplicate domain ignoring case";
    actions = entry:
      lib.unique (
        map (name: {
          kind = "process";
          target = name;
        })
        entry.onChange.restartProcesses
        ++ lib.optional entry.onChange.activateSettings {
          kind = "activateSettings";
          target = "";
        }
        ++ map (name: {
          kind = "service";
          target = name;
        })
        entry.onChange.restartServices
      );
    domains = lib.optionals pkgs.stdenv.hostPlatform.isDarwin (lib.mapAttrsToList (name: entry: {
        domain = name;
        values = map (leaf: {
          inherit (leaf) path;
          xml = plist.toPlist leaf.value;
        }) (leaves [] entry.settings);
        actions = actions entry;
      })
      declared);
    manifest = pkgs.writeText "hjem-defaults.json" (builtins.toJSON domains);
    reconciler = pkgs.callPackage ./reconciler/package.nix {};
    apply =
      if !pkgs.stdenv.hostPlatform.isDarwin
      then pkgs.writeShellScriptBin "apply" "exit 0"
      else
        pkgs.runCommand "hjem-defaults" {} ''
          mkdir -p "$out/bin"
          cp ${manifest} "$out/defaults.json"
          cat > "$out/bin/apply" <<'EOF'
          #!${pkgs.runtimeShell}
          exec ${reconciler}/bin/hjem-defaults-reconcile "$(cd "$(${pkgs.coreutils}/bin/dirname "$0")/.." && pwd)" ${lib.escapeShellArg config.directory} ${config.serviceManager.restart}
          EOF
          chmod +x "$out/bin/apply"
        '';
  in {
    options = {
      platform.darwin.defaults = mkOption {
        type = types.attrsOf domain;
        default = {};
        description = "Hjem-owned user defaults, by preferences domain; removing a declaration restores the value it had before it was declared.";
      };
    };
    config = {
      applySteps.defaults = {
        package = apply.overrideAttrs (_: {
          passthru = {inherit domains;};
        });
        after = ["services"];
      };
      assertions =
        map (problem: {
          assertion = false;
          message = "Hjem user defaults: ${problem}";
        })
        (lib.optionals pkgs.stdenv.hostPlatform.isDarwin problems);
    };
  };

  tests.fixture = ["services"];
  tests.cases = {pkgs, ...}: let
    inherit (pkgs) lib;
    darwin = ["aarch64-darwin"];
    inf = 1.0e308 * 10.0;
    controls = builtins.fromJSON ''["\u0001", "\u001f"]'';
    settings = name: value: {platform.darwin.defaults.${name}.settings = value;};
    good = {
      service.hjem.always.userServices.tool.command = ["/bin/true"];
      first.hjem.always.platform.darwin.defaults = {
        "com.example.app" = {
          settings = {
            flag = true;
            count = -1;
            ratio = 0.1 + 0.2;
            tiny = 1.0e-7;
            blob = mylib.plist.data "hi";
            "A&B" = {
              nested = ["<value>"];
              deeper.leaf = "y";
              empty = {};
            };
          };
          onChange = {
            restartProcesses = ["Dock" "Finder"];
            activateSettings = true;
            restartServices = ["tool"];
          };
        };
        NSGlobalDomain.settings.name = "value";
      };
      second.hjem.always.platform.darwin.defaults."com.example.app" = {
        settings.other = "x";
        onChange.restartProcesses = ["Dock"];
      };
    };
  in {
    lowering = {
      protects = "declared settings lower to plist values that parse back to them, and service names to restart actions";
      platforms = darwin;
      modules = good;
      expr = result: let
        domains = lib.listToAttrs (map (entry: lib.nameValuePair entry.domain entry) result.apply.steps.defaults.domains);
        app = domains."com.example.app";
        values = lib.listToAttrs (map (leaf: lib.nameValuePair (lib.concatStringsSep "/" leaf.path) leaf.xml) app.values);
      in {
        paths = map (leaf: leaf.path) app.values;
        xml = {
          flag = lib.hasInfix "<true/>" values.flag;
          count = lib.hasInfix "<integer>-1</integer>" values.count;
          ratio = lib.hasInfix "<real>0.30000000000000004</real>" values.ratio;
          tiny = lib.hasInfix "<real>1e-07</real>" values.tiny;
          blob = lib.hasInfix "<data>aGk=</data>" values.blob;
          nested = lib.hasInfix "<string>&lt;value&gt;</string>" values."A&B/nested";
        };
        inherit (app) actions;
        globalActions = domains.NSGlobalDomain.actions;
      };
      expected = {
        paths = [["A&B" "deeper" "leaf"] ["A&B" "nested"] ["blob"] ["count"] ["flag"] ["other"] ["ratio"] ["tiny"]];
        xml = {
          flag = true;
          count = true;
          ratio = true;
          tiny = true;
          blob = true;
          nested = true;
        };
        actions = [
          {
            kind = "process";
            target = "Dock";
          }
          {
            kind = "process";
            target = "Finder";
          }
          {
            kind = "activateSettings";
            target = "";
          }
          {
            kind = "service";
            target = "tool";
          }
        ];
        globalActions = [];
      };
    };
    linux-ignored = {
      protects = "Darwin defaults declarations are ignored on Linux";
      host.system = "x86_64-linux";
      modules.fixture.hjem.always = settings "com.example" {ratio = 0.5;};
      expr = result: {
        inherit (result) failedAssertions;
        inherit (result.apply.steps.defaults) domains;
      };
      expected = {
        failedAssertions = [];
        domains = [];
      };
    };
    invalid-declarations = {
      protects = "declarations with unsupported plist values, control characters, empty keys, invalid or case-colliding domains, or unknown/internal restart services are rejected with reasons";
      platforms = darwin;
      modules.fixture.hjem.always = {
        userServices.group.type = "internal";
        platform.darwin.defaults = {
          "com.example.values".settings = {
            ratio = inf;
            list = [{nested = inf - inf;}];
            missing = null;
            outer = {
              ratio = -inf;
              "" = "value";
            };
            "bad${builtins.head controls}" = "value";
            "" = "value";
            ctrl0 = [(builtins.elemAt controls 0)];
            ctrl1 = [(builtins.elemAt controls 1)];
          };
          "../escape".settings.key = "value";
          "-g".settings.key = "value";
          "com.example.dup".settings.a = "a";
          "Com.Example.Dup".settings.b = "b";
          "com.example.svc".onChange.restartServices = ["missing" "group"];
        };
      };
      expr = result: let
        msgs = result.failedAssertions;
        has = needle: lib.any (lib.hasInfix needle) msgs;
      in
        lib.filter (needle: !has needle) [
          ''com.example.values ["ratio"]: unsupported plist value''
          ''com.example.values ["list"]: unsupported plist value''
          ''com.example.values ["missing"]: unsupported plist value''
          ''com.example.values ["outer","ratio"]: unsupported plist value''
          ''com.example.values: invalid key in ["outer",""]''
          ''com.example.values: invalid key in [""]''
          ''com.example.values: invalid key in ["bad\u0001"]''
          ''com.example.values ["ctrl0"]: XML control characters''
          ''com.example.values ["ctrl1"]: XML control characters''
          "../escape: invalid domain name"
          "-g: invalid domain name"
          "duplicate domain ignoring case"
          "unknown service missing"
          "group is an internal service"
        ];
      expected = [];
    };
  };
}
