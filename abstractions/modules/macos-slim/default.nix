{
  delib,
  lib,
  ...
}: let
  # Verified against macOS 26.5 /System/Library/LaunchDaemons and
  # /System/Library/LaunchAgents plists.
  # Excludes anything required by SSH, networking/DNS, Keychain/TLS, APFS/Nix,
  # WindowServer/loginwindow, ScreenSharing, dinit, or Phi Browser.
  # bluetoothd is intentionally excluded: disabling it makes coreaudiod's
  # BTAudioHALPlugin spin against launchd and leak memory.
  serviceGroups = {
    spotlight = {
      system = [
        "com.apple.metadata.mds"
        "com.apple.metadata.mds.index"
        "com.apple.metadata.mds.scan"
        "com.apple.metadata.mds.spindump"
        "com.apple.msrpc.mdssvc"
        "com.apple.diagnosticextensions.osx.spotlight.helper"
      ];
      user = [
        "com.apple.Spotlight"
        "com.apple.corespotlightd"
        "com.apple.spotlightknowledged"
        "com.apple.spotlightknowledged.updater"
        "com.apple.spotlightknowledged.importer"
      ];
    };

    siri = {
      system = [
        "com.apple.coreduetd"
        "com.apple.ospredictiond"
        "com.apple.assetsubscriptiond"
      ];
      user = [
        "com.apple.assistantd"
        "com.apple.assistant_service"
        "com.apple.assistant_cdmd"
        "com.apple.Siri.agent"
        "com.apple.siriactionsd"
        "com.apple.siriinferenced"
        "com.apple.siriknowledged"
        "com.apple.sirittsd"
        "com.apple.corespeechd"
        "com.apple.intelligenceplatformd"
        "com.apple.intelligencecontextd"
        "com.apple.knowledgeconstructiond"
        "com.apple.knowledge-agent"
        "com.apple.generativeexperiencesd"
        "com.apple.privatecloudcomputed"
        "com.apple.suggestd"
        "com.apple.duetexpertd"
        "com.apple.proactiveeventtrackerd"
        "com.apple.BiomeAgent"
        "com.apple.ContextStoreAgent"
        "com.apple.mlhostd"
        "com.apple.ModelCatalogAgent"
        "com.apple.jetpackassetd"
        "com.apple.ciphermld"
        "com.apple.milod"
        "com.apple.parsecd"
        "com.apple.tipsd"
        "com.apple.ap.promotedcontentd"
      ];
    };

    softwareUpdate = {
      system = [
        "com.apple.softwareupdated"
        "com.apple.suhelperd"
        "com.apple.mobile.softwareupdated"
      ];
      user = [
        "com.apple.SoftwareUpdateNotificationManager"
        "com.apple.appstoreagent"
        "com.apple.managedappdistributionagent"
        "com.apple.amsaccountsd"
        "com.apple.amsengagementd"
        "com.apple.amsondevicestoraged"
      ];
    };

    wallpaperAgent = {
      system = [];
      user = [
        "com.apple.wallpaper.agent"
      ];
    };

    wifi = {
      system = [
        "com.apple.airportd"
        "com.apple.WirelessRadioManager"
        "com.apple.wifianalyticsd"
      ];
      user = [
        "com.apple.wifi.WiFiAgent"
      ];
    };

    widgets = {
      system = [];
      user = [
        "com.apple.chronod"
        "com.apple.weatherd"
        "com.apple.liveactivitiesd"
      ];
    };

    mediaAnalysis = {
      system = [];
      user = [
        "com.apple.photoanalysisd"
        "com.apple.mediaanalysisd"
        "com.apple.photolibraryd"
        "com.apple.quicklook.ThumbnailsAgent"
      ];
    };

    icloudAndContinuity = {
      system = [
        "com.apple.AirPlayXPCHelper"
        "com.apple.cloudd"
        "com.apple.gamepolicyd"
        "com.apple.icloud.findmydeviced"
        "com.apple.icloud.searchpartyd"
        "com.apple.locationd"
        "com.apple.mediaremoted"
        "com.apple.nearbyd"
      ];
      user = [
        "com.apple.AirPlayUIAgent"
        "com.apple.AMPArtworkAgent"
        "com.apple.AMPDeviceDiscoveryAgent"
        "com.apple.AMPLibraryAgent"
        "com.apple.CoreLocationAgent"
        "com.apple.Maps.mapssyncd"
        "com.apple.Safari.PasswordBreachAgent"
        "com.apple.Safari.SafeBrowsing.Service"
        "com.apple.SafariBookmarksSyncAgent"
        "com.apple.ScreenTimeAgent"
        "com.apple.StatusKitAgent"
        "com.apple.UsageTrackingAgent"
        "com.apple.appleaccountd"
        "com.apple.bird"
        "com.apple.calaccessd"
        "com.apple.cloudd"
        "com.apple.coreservices.useractivityd"
        "com.apple.email.maild"
        "com.apple.findmy.findmylocateagent"
        "com.apple.followupd"
        "com.apple.geoanalyticsd"
        "com.apple.homed"
        "com.apple.homeenergyd"
        "com.apple.icloud.searchpartyuseragent"
        "com.apple.identityservicesd"
        "com.apple.imagent"
        "com.apple.imautomatichistorydeletionagent"
        "com.apple.itunescloudd"
        "com.apple.passd"
        "com.apple.remindd"
        "com.apple.replayd"
        "com.apple.routined"
        "com.apple.sharingd"
        "com.apple.syncdefaultsd"
        "com.apple.telephonyutilities.callservicesd"
      ];
    };

    unusedHardware = {
      system = [
        "com.apple.GameController.gamecontrollerd"
        "com.apple.accessoryd"
        "com.apple.accessoryupdaterd"
        "com.apple.appleh13camerad"
        "com.apple.appleh16camerad"
        "com.apple.biometrickitd"
        "com.apple.cameracaptured"
        "com.apple.cmio.registerassistantservice"
        "com.apple.cmio.uvcassistantextension"
        "com.apple.corebrightnessd"
        "com.apple.corerepaird"
      ];
      user = [
        "com.apple.accessibility.axassetsd"
        "com.apple.accessibility.heard"
        "com.apple.cmio.ContinuityCaptureAgent"
      ];
    };

    telemetryAndBackups = {
      system = [
        "com.apple.PerfPowerServices"
        "com.apple.PerfPowerServicesExtended"
        "com.apple.SubmitDiagInfo"
        "com.apple.analyticsd"
        "com.apple.audioanalyticsd"
        "com.apple.backupd"
        "com.apple.backupd-helper"
        "com.apple.diagnosticextensions.osx.timemachine.helper"
        "com.apple.ecosystemanalyticsd"
        "com.apple.osanalytics.osanalyticshelper"
        "com.apple.perfpowermetricd"
        "com.apple.rtcreportingd"
        "com.apple.spindump"
        "com.apple.symptomsd"
        "com.apple.symptomsd-diag"
        "com.apple.systemstats.analysis"
        "com.apple.triald.system"
      ];
      user = [
        "com.apple.diagnostics_agent"
        "com.apple.dprivacyd"
        "com.apple.dt.CommandLineTools.installondemand"
        "com.apple.ndoagent"
        "com.apple.noticeboard.agent"
        "com.apple.triald"
      ];
    };
  };

  sipOnlyOptions = [
    "wallpaperAgent"
    "wifi"
    "widgets"
    "mediaAnalysis"
    "icloudAndContinuity"
    "unusedHardware"
  ];

  disableServicesTool = pkgs:
    pkgs.stdenvNoCC.mkDerivation {
      pname = "macos-slim-disable-services";
      version = "0";
      src = lib.fileset.toSource {
        root = ./.;
        fileset = lib.fileset.unions [./disable-services.sh ./test-disable-services.sh];
      };
      doCheck = true;
      buildPhase = "true";
      checkPhase = ''
        runHook preCheck
        sh -n disable-services.sh
        sh -n test-disable-services.sh
        sh test-disable-services.sh ./disable-services.sh
        runHook postCheck
      '';
      installPhase = ''
        runHook preInstall
        mkdir -p "$out/bin"
        install -m 755 disable-services.sh "$out/bin/macos-slim-disable-services"
        runHook postInstall
      '';
    };
in
  delib.module ({
    cfg,
    myconfig,
    ...
  }: let
    allOptionNames = [
      "pruneAppleServices"
      "spotlight"
      "siri"
      "softwareUpdate"
      "visualEffects"
      "bluetoothPowerOff"
      "wallpaperAgent"
      "wifi"
      "widgets"
      "mediaAnalysis"
      "icloudAndContinuity"
      "unusedHardware"
      "telemetryAndBackups"
    ];
    anySelected = lib.any (name: cfg.${name}) allOptionNames;
    selectedLabels = domain:
      lib.optionals cfg.pruneAppleServices (
        lib.unique (lib.concatMap (name:
            lib.optionals cfg.${name} serviceGroups.${name}.${domain}) (builtins.attrNames serviceGroups))
      );
    systemDaemonLabels = selectedLabels "system";
    userAgentLabels = selectedLabels "user";
  in {
    name = "macos-slim";
    tests.fixture = ["defaults" "host"];
    meta.description = "Trim macOS background features, indexing, visual effects, and SIP-protected Apple launchd services by capability; one-way OS changes (`mdutil`, `launchctl disable`) are not reversed automatically when turned off.";

    options = with delib; {
      pruneAppleServices = boolOption false "Also disable and boot out SIP-protected Apple launchd services for selected groups (requires SIP disabled).";
      spotlight = boolOption false "Turn off Spotlight indexing and hide its menu item, plus disable Spotlight launchd services when `pruneAppleServices` is true.";
      siri = boolOption false "Disable Siri and Assistant preferences, plus Siri/Apple Intelligence launchd services when `pruneAppleServices` is true.";
      softwareUpdate = boolOption false "Disable automatic macOS and App Store update checks, plus update/store launchd services when `pruneAppleServices` is true.";
      visualEffects = boolOption false "Reduce transparency, motion, and window animations.";
      bluetoothPowerOff = boolOption false "Set the Bluetooth controller power state to off without disabling `bluetoothd`.";
      wallpaperAgent = boolOption false "Disable `com.apple.wallpaper.agent` so no wallpaper processes run; requires `pruneAppleServices = true`.";
      wifi = boolOption false "Disable Wi-Fi daemons and agents (for hosts without Wi-Fi hardware); requires `pruneAppleServices = true`.";
      widgets = boolOption false "Disable WidgetKit (`chronod`) and weather/live-activity agents; requires `pruneAppleServices = true`.";
      mediaAnalysis = boolOption false "Disable Photos/media analysis and QuickLook thumbnail agents; requires `pruneAppleServices = true`.";
      icloudAndContinuity = boolOption false "Disable iCloud, AirPlay, Continuity, Telephony, Messages, HomeKit, and Media library services; requires `pruneAppleServices = true`.";
      unusedHardware = boolOption false "Disable camera, biometric, brightness, and accessory services absent on headless or virtual Macs; requires `pruneAppleServices = true`.";
      telemetryAndBackups = boolOption false "Suppress crash reporter dialogs, plus disable analytics, spindump, diagnostics, and Time Machine services when `pruneAppleServices` is true.";
    };

    constraints.always =
      [
        {
          assertion = !anySelected || lib.hasSuffix "-darwin" myconfig.host.system;
          message = "macos-slim options require a Darwin host";
        }
      ]
      ++ map (name: {
        assertion = !cfg.${name} || cfg.pruneAppleServices;
        message = "macos-slim.${name} = true requires macos-slim.pruneAppleServices = true";
      })
      sipOnlyOptions;

    hjem.always = {pkgs, ...}: let
      disableServices = disableServicesTool pkgs;
      userAgentsFile = pkgs.writeText "macos-slim-user-agents" (lib.concatStringsSep "\n" userAgentLabels + "\n");
      agentsApply = pkgs.writeShellScriptBin "apply" ''
        set -eu
        exec ${disableServices}/bin/macos-slim-disable-services \
          --domain "user/$(/usr/bin/id -u)" \
          --labels-file ${userAgentsFile} \
          --host ${lib.escapeShellArg myconfig.host.name}
      '';
    in {
      platform.darwin.defaults = lib.mkMerge [
        (lib.mkIf cfg.spotlight {
          "com.apple.Spotlight".settings.MenuItemHidden = 1;
        })
        (lib.mkIf cfg.siri {
          "com.apple.assistant.support".settings = {
            "Assistant Enabled" = false;
            "Search Queries Data Sharing Status" = 2;
          };
          "com.apple.Siri".settings = {
            StatusMenuVisible = false;
            UserHasDeclinedEnable = true;
            VoiceTriggerUserEnabled = false;
          };
        })
        (lib.mkIf cfg.softwareUpdate {
          "com.apple.SoftwareUpdate".settings = {
            AutomaticCheckEnabled = false;
            AutomaticDownload = false;
            CriticalUpdateInstall = false;
          };
          "com.apple.commerce".settings.AutoUpdate = false;
        })
        (lib.mkIf cfg.telemetryAndBackups {
          "com.apple.CrashReporter".settings.DialogType = "none";
        })
        (lib.mkIf cfg.visualEffects {
          NSGlobalDomain = {
            settings = {
              NSAutomaticWindowAnimationsEnabled = false;
              NSBrowserColumnAnimationSpeedMultiplier = 0.0;
              NSDocumentRevisionsWindowTransformAnimation = false;
              NSScrollAnimationEnabled = false;
              NSScrollViewRubberbanding = false;
              NSWindowResizeTime = 0.001;
              QLPanelAnimationDuration = 0.0;
            };
            onChange.activateSettings = true;
          };
          "com.apple.universalaccess" = {
            settings = {
              reduceMotion = true;
              reduceTransparency = true;
            };
            onChange.activateSettings = true;
          };
        })
      ];

      applySteps = lib.mkIf (userAgentLabels != []) {
        macos-slim-agents = {
          package = agentsApply;
          after = ["defaults"];
        };
      };
    };

    darwin.always = {pkgs, ...}: let
      disableServices = disableServicesTool pkgs;
      systemDaemonsFile = pkgs.writeText "macos-slim-system-daemons" (lib.concatStringsSep "\n" systemDaemonLabels + "\n");
      hasDarwinWork = cfg.softwareUpdate || cfg.bluetoothPowerOff || cfg.spotlight || systemDaemonLabels != [];
    in
      lib.mkIf hasDarwinWork {
        # Removing these options does not reverse one-way OS state:
        # re-enable Spotlight with `sudo mdutil -a -i on`, restore Bluetooth
        # power with `sudo defaults write /Library/Preferences/com.apple.Bluetooth ControllerPowerState -int 1`,
        # and re-enable launchd services with `launchctl enable` + `bootstrap`.
        system.activationScripts.extraActivation.text = lib.mkAfter ''
          echo "applying macos-slim system settings..." >&2
          ${lib.optionalString cfg.softwareUpdate ''
            /usr/bin/defaults write /Library/Preferences/com.apple.SoftwareUpdate AutomaticCheckEnabled -bool false
            /usr/bin/defaults write /Library/Preferences/com.apple.SoftwareUpdate AutomaticDownload -bool false
            /usr/bin/defaults write /Library/Preferences/com.apple.SoftwareUpdate AutomaticallyInstallMacOSUpdates -bool false
            /usr/bin/defaults write /Library/Preferences/com.apple.SoftwareUpdate ConfigDataInstall -bool false
            /usr/bin/defaults write /Library/Preferences/com.apple.SoftwareUpdate CriticalUpdateInstall -bool false
          ''}
          ${lib.optionalString cfg.bluetoothPowerOff ''
            /usr/bin/defaults write /Library/Preferences/com.apple.Bluetooth ControllerPowerState -int 0
          ''}
          ${lib.optionalString cfg.spotlight ''
            if /usr/bin/mdutil -s / 2>/dev/null | /usr/bin/grep -q "Indexing enabled"; then
              echo "disabling Spotlight indexing..." >&2
              /usr/bin/mdutil -a -i off >/dev/null 2>&1 || true
              /usr/bin/mdutil -a -E >/dev/null 2>&1 || true
            fi
          ''}
          ${lib.optionalString (systemDaemonLabels != []) ''
            ${disableServices}/bin/macos-slim-disable-services \
              --domain system \
              --labels-file ${systemDaemonsFile} \
              --host ${lib.escapeShellArg myconfig.host.name}
          ''}
        '';
      };
  })
