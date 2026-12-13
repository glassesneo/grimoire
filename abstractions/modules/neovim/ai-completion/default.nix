{
  delib,
  lib,
  ...
}:
delib.module ({
  cfg,
  myconfig,
  ...
}: {
  name = "neovim.ai-completion";
  meta.description = "Provide switchable inline AI completions through Minuet.";

  options = with delib; {
    enable = boolOption true;
    model = strOption "gpt-6.2-sol" "OpenAI-compatible model used at startup.";
    endpoint = strOption "https://api.openai.iniad.org/api/v1/chat/completions" "Endpoint for the OpenAI-compatible choice.";
    anthropic.model = strOption "claude-sonnet-5-5";
    anthropic.endpoint = strOption "https://api.anthropic.iniad.org/api/v1/messages";
  };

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
    initLua = ''
      vim.g.grimoire_ai_completion = ${lib.generators.toLua {} {inherit (cfg) model endpoint anthropic;}}
    '';
    plugins.dev.grimoire-ai-completion = {
      pure = ./config;
      impure = "~/grimoire/abstractions/modules/neovim/ai-completion/config";
    };
  };
})
