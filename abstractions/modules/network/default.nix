{delib, ...}:
delib.module {
  name = "network";
  meta.description = "Tune macOS TCP congestion control and socket buffers at boot.";

  options = with delib; {
    enable = boolOption true;
  };

  darwin.ifEnabled = {
    launchd.daemons.network-sysctl.serviceConfig = {
      ProgramArguments = [
        "/usr/sbin/sysctl"
        "-w"
        "net.inet.tcp.l4s=1"
        "net.inet.tcp.autorcvbufmax=16777216"
        "net.inet.tcp.autosndbufmax=16777216"
      ];
      RunAtLoad = true;
    };
  };
}
