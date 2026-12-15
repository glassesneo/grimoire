{delib, ...}:
delib.module ({myconfig, ...}: {
  name = "neovim.languages.objc";
  tests.fixture = ["neovim.languages" "neovim.lsp" "neovim.treesitter"];
  meta.description = "Configure Objective-C editing support in Neovim.";

  options.enable = delib.boolOption true;

  myconfig.ifEnabled = {
    neovim.lsp.registrations = {
      objc = {
        filetypes = [
          "objc"
          "objcpp"
        ];
        servers.clangd.format = true;
      };
    };
    neovim.treesitter.registrations = {
      objc = {
        grammars = with myconfig.neovim.treesitter.grammars; [objc];
        filetypes = {
          objc = "objc";
          objcpp = "objc";
        };
      };
    };
  };
})
