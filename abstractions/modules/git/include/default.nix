{delib, ...}:
delib.module ({myconfig, ...}: {
  name = "git.include";
  tests.fixture = ["git" "secrets"];
  meta.description = "Configure Git settings through includes.";

  options.enable = delib.boolOption true;

  constraints.ifEnabled = [
    {
      assertion = myconfig.secrets.enable;
      message = "git.include requires secrets.enable = true to decrypt iniad-gitconfig";
    }
  ];

  myconfig.ifEnabled.secrets.required = ["iniad-gitconfig"];

  # Git skips a missing include silently, so repositories work before the secret
  # is activated.
  hjem.ifEnabled = {config, ...}: {
    git.includes."gitdir:${config.directory}/iniad/" = config.secrets.paths.iniad-gitconfig;
    # A domain pattern keeps the address in the secret out of the store.
    git.signingPrincipals = ["*@iniad.org"];
  };
})
