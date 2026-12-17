{mylib, ...}:
mylib.rice {
  name = "default";
  myconfig = {
    roles.login-shell.enable = true;
    roles.colorscheme = {
      enable = true;
      holder = "colorscheme.rose-pine";
    };
    neovim = {
      border = "rounded";
      bars = {
        modeEnds = {
          left = "█";
          right = "█";
        };
        bufferAccent = "▎";
      };
    };
    secrets.names = [
      "vercel-ai-gateway-api-key"
      "openrouter-api-key"
      "opencode-api-key"
      "mistral-api-key"
      "zai-api-key"
      "cohere-api-key"
      "command-code-api-key"
    ];
  };
}
