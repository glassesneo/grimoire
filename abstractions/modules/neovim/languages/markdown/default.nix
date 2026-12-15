{delib, ...}:
delib.module ({myconfig, ...}: {
  name = "neovim.languages.markdown";
  tests.fixture = ["neovim.languages" "neovim.treesitter"];
  meta.description = "Configure Markdown editing support in Neovim.";

  options.enable = delib.boolOption true;

  myconfig.ifEnabled.neovim.treesitter.registrations = {
    markdown = {
      grammars = with myconfig.neovim.treesitter.grammars; [markdown markdown_inline];
      filetypes = {markdown = "markdown";};
    };
  };
})
