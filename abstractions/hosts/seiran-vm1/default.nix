{delib, ...}:
delib.host {
  name = "seiran-vm1";
  system = "aarch64-darwin";
  user = {
    name = "neo";
    uid = 502;
  };
  rice = "default";

  myconfig.ifEnabled = {
    zoom.enable = false;
    spaces = {
      hideDesktop = true;
      hideWidgets = true;
    };
    macos-slim = {
      pruneAppleServices = true;
      spotlight = true;
      siri = true;
      softwareUpdate = true;
      visualEffects = true;
      bluetoothPowerOff = true;
      wallpaperAgent = true;
      wifi = true;
      widgets = true;
      mediaAnalysis = true;
      icloudAndContinuity = true;
      unusedHardware = true;
      telemetryAndBackups = true;
    };
    phi = {
      enable = true;
      ai.enable = false;
    };
    ssh.remote.enable = true;
    # The VM's disk keeps about 35 GiB free, below the default min-free, which
    # made every copy into the store run a collection.
    nix = {
      minFree = 5;
      maxFree = 15;
      gcRetention = "3d";
      keepOutputs = false;
    };
    mcp.web.enable = true;
    pi.mcpServers = ["web"];
    claude-code.unattended = true;
    antigravity-cli.unattended = true;
    edith = {
      enable = true;
      access.restricted = {
        tools = [];
        mcpServers = ["web"];
        maxTurns = 20;
      };
      personas.edith = {
        model = {
          provider = "openrouter";
          modelId = "nvidia/nemotron-3-ultra-550b-a55b:free";
        };
        thinkingLevel = "medium";
      };
      providers = ["ai-mop-responses"];
    };
  };

  darwin.ifEnabled = {
    system.stateVersion = 4;
    ids.gids.nixbld = 350;

    nix = {
      distributedBuilds = true;
      settings = {
        max-jobs = 0;
        builders-use-substitutes = true;
      };
      buildMachines = [
        {
          hostName = "192.168.64.1";
          protocol = "ssh-ng";
          sshUser = "neo";
          sshKey = "/var/root/.ssh/nix-host-builder";
          system = "aarch64-darwin";
          maxJobs = 4;
          speedFactor = 2;
          supportedFeatures = [
            "benchmark"
            "big-parallel"
          ];
          mandatoryFeatures = [];
        }
      ];
    };
  };
}
