// AquaSKK reads Control keys in text fields, as it does in Neovim's insert mode.
glide.keymaps.del("insert", "<C-d>");
glide.keymaps.del("insert", "<C-u>");
glide.keymaps.del("insert", "<C-h>");
glide.keymaps.del("insert", "<C-l>");
glide.keymaps.del("insert", "<C-j>");
glide.keymaps.del("insert", "<C-k>");
glide.keymaps.del("insert", "<C-o>");
glide.keymaps.del("insert", "<C-i>");
glide.keymaps.del("normal", "<C-h>");
glide.keymaps.del("normal", "<C-l>");
glide.keymaps.del("normal", "<C-j>");
glide.keymaps.del("normal", "<C-k>");

glide.keymaps.set("normal", "H", "tab_prev");
glide.keymaps.set("normal", "L", "tab_next");
glide.keymaps.set("normal", "<leader>h", "motion ^");
glide.keymaps.set("normal", "<leader>l", "motion $");

// <leader>f shows the tab list, as Space f shows Neovim's explorer.
glide.keymaps.set("normal", "<leader>F", "hint --location=browser-ui");
glide.keymaps.set(
  "normal",
  "<leader>f",
  async () => {
    // The config cannot reach the sidebar itself; Ctrl-Z is Firefox's sidebar shortcut.
    await glide.keys.send("<C-z>");
  },
  { description: "Show or hide the vertical tab list" },
);
glide.keymaps.set("command", "<C-n>", "commandline_focus_next");
glide.keymaps.set("command", "<C-p>", "commandline_focus_back");

let current_tab: number | undefined;
let previous_tab: number | undefined;

glide.autocmds.create("ConfigLoaded", () => {
  browser.tabs.onActivated.addListener(({ tabId }) => {
    if (tabId === current_tab) {
      return;
    }
    previous_tab = current_tab;
    current_tab = tabId;
  });
});

glide.keymaps.set(
  "normal",
  "<C-6>",
  async () => {
    if (previous_tab === undefined) {
      return;
    }
    await browser.tabs.update(previous_tab, { active: true });
  },
  { description: "Switch to the previously active tab" },
);
