{
  description = "grimoire: my computing environment, built with Denix";
  outputs = {self, ...} @ args: let
    inputs = (import ./.tack) {
      overrides = args.tackOverrides or {};
    };
    inherit (inputs) nixpkgs denix treefmt-nix;
    inherit (nixpkgs) lib;
    mylib = import ./lib {inherit lib;};
    systems = ["aarch64-darwin" "aarch64-linux" "x86_64-linux"];
    forAllSystems = lib.genAttrs systems;

    compose = abstractions:
      denix.lib.denixConfiguration {
        extraInputs = inputs;
        specialArgs = {
          inherit mylib;
          delib.role = mylib.roles.declare denix.lib;
        };

        modules =
          [
            denix.denixModules.nixDarwin
            ./adapters/hjem
            ./adapters/bundles.nix
            ./extensions/hosts.nix
            ./extensions/module-constraints.nix
            ./extensions/module-dependencies.nix
            ./extensions/module-metadata.nix
            ./extensions/module-tests.nix
            ./extensions/provenance.nix
            ./extensions/rices.nix
            ./extensions/roles.nix
          ]
          ++ abstractions;
      };

    configuration = compose (lib.fileset.toList (
      lib.fileset.fileFilter
      (file: file.name == "default.nix")
      ./abstractions
    ));

    hosts = configuration.config.hosts;

    # Defaults read a placeholder host whose values are the `myconfig.host`
    # expressions they stand for; its system stays real because nix-darwin and
    # packages are evaluated for it.
    authoring = import ./lib/authoring.nix {inherit lib;} (let
      docsSystem = "aarch64-darwin";
      host = "\${myconfig.host.name}";
      userName = "\${myconfig.host.user.name}";
      homeDirectory = "\${myconfig.host.user.homeDirectory}";
      placeholder = configuration.extendModules {
        modules = [
          ({delib, ...}:
            delib.host {
              name = host;
              system = docsSystem;
              user = {
                name = userName;
                inherit homeDirectory;
              };
            })
        ];
      };
    in {
      inherit host;
      library = mylib.library {
        entries = {
          inherit mylib;
          delib.role = mylib.roles.declare denix.lib;
        };
        internal = map (path: "mylib.${path}") mylib.internal;
      };
      sources =
        lib.mapAttrs (_: input: input.outPath or input)
        (removeAttrs inputs ["_meta" "_patched" "_nested" "__functor"]);
      configuration = placeholder;
      root = self;
      pkgs = nixpkgs.legacyPackages.${docsSystem};
      moduleSystems = {
        hjem =
          (configuration.genSystem {
            moduleSystem = "hjem";
            extraArgs = {
              inherit homeDirectory;
              system = docsSystem;
              username = userName;
            };
          }).options;
        darwin =
          (placeholder.genSystem {
            moduleSystem = "darwin";
            inherit host;
          }).options;
        bundles =
          (configuration.genSystem {
            moduleSystem = "bundles";
            extraArgs.system = docsSystem;
          }).options;
      };
    });

    darwinConfigurations =
      builtins.mapAttrs
      (hostName: _:
        configuration.genSystem {
          moduleSystem = "darwin";
          host = hostName;
        })
      (lib.filterAttrs
        (_: host: (lib.systems.elaborate host.system).isDarwin)
        hosts);

    hjemConfigurations =
      lib.mapAttrs'
      (hostName: host:
        lib.nameValuePair "${host.user.name}@${hostName}" (builtins.removeAttrs (configuration.genSystem {
          moduleSystem = "hjem";
          host = hostName;

          extraArgs = {
            inherit (host) system;
            inherit (host.user) homeDirectory;
            username = host.user.name;
          };
        }) ["options"]))
      hosts;

    perSystem = forAllSystems (system: let
      pkgs = nixpkgs.legacyPackages.${system};
      treefmt = import ./treefmt.nix {inherit pkgs treefmt-nix;};
      publishedBundles =
        (configuration.genSystem {
          moduleSystem = "bundles";
          extraArgs = {inherit system;};
        }).packages;
      existingPackages = {
        hjem = inputs.hjem.packages.${system}.hjem;
      };
      packageCollisions = builtins.attrNames (builtins.intersectAttrs existingPackages publishedBundles);

      checkOutputs = import ./checks {
        inherit inputs denix pkgs system configuration compose authoring;
        formatting = treefmt.config.build.check self;
        outputs = {
          packages = self.packages.${system};
          formatter = self.formatter.${system};
          shell = import ./shell.nix {inherit system inputs;};
        };
        hosts =
          lib.mapAttrs (hostName: host: {
            hjem = hjemConfigurations."${host.user.name}@${hostName}";
            darwin = darwinConfigurations.${hostName} or null;
          })
          (lib.filterAttrs (_: host: host.system == system) hosts);
      };
    in {
      packages =
        if packageCollisions != []
        then throw "Published bundles collide with existing packages: ${lib.concatStringsSep ", " packageCollisions}"
        else existingPackages // publishedBundles;

      formatter = treefmt.config.build.wrapper;
      inherit checkOutputs;
      inherit (checkOutputs) checks;
    });
  in {
    packages = lib.mapAttrs (_: outputs: outputs.packages) perSystem;
    formatter = lib.mapAttrs (_: outputs: outputs.formatter) perSystem;
    checks = lib.mapAttrs (_: outputs: outputs.checks) perSystem;
    lib.bun = lib.mapAttrs (_: outputs: outputs.checkOutputs.bunManifests) perSystem;
    lib.checks = lib.mapAttrs (_: outputs: outputs.checkOutputs.metadata) perSystem;
    lib.authoring = {
      inherit (authoring) modules reference;
    };
    lib.moduleOptions = authoring.moduleOptions;
    lib.compose = compose;

    inherit darwinConfigurations hjemConfigurations;
  };
}
