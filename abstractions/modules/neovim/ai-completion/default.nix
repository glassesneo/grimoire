{delib, ...}:
delib.module ({myconfig, ...}: {
  name = "neovim.ai-completion";
  meta.description = "Provide switchable inline AI completions through Minuet.";

  options.enable = delib.boolOption true;

  constraints.ifEnabled = [
    {
      assertion = myconfig.secrets.enable;
      message = "neovim.ai-completion.enable = true requires secrets.enable = true to decrypt ai-mop-api-key";
    }
  ];

  myconfig.ifEnabled.secrets.required = ["ai-mop-api-key"];

  myconfig.ifEnabled.neovim.settings = {pkgs, ...}: {
    plugins.opt = [
      (pkgs.vimPlugins.minuet-ai-nvim // {dependencies = [];})
      pkgs.vimPlugins.plenary-nvim
    ];
    extraBinPath = [pkgs.curl];
    plugins.dev.grimoire-ai-completion = {
      pure = ./config;
      impure = "~/grimoire/abstractions/modules/neovim/ai-completion/config";
    };
  };
})
