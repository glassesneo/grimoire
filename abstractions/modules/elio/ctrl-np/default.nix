{delib, ...}:
delib.module {
  name = "elio.ctrl-np";
  tests.fixture = ["elio"];
  meta.description = "Move through elio's search results and scroll its help, which elio hard-codes, with Ctrl-N and Ctrl-P.";

  options.enable = delib.boolOption true;

  myconfig.ifEnabled.elio = {
    settings.keys = {
      fuzzy_previous_result = ["up" "ctrl+p"];
      fuzzy_next_result = ["down" "ctrl+n"];
    };
    patches = [./ctrl-np.patch];
  };
}
