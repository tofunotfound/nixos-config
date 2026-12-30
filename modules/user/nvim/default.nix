{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.userSettings.nvim;
in

{
  options.userSettings.nvim.enable = lib.mkEnableOption "nvim settings";

  config = lib.mkIf cfg.enable {
    home.packages = with pkgs; [
      ripgrep
      fd
    ];

    programs.neovim = {
      enable = true;

      plugins = with pkgs.vimPlugins; [
        telescope-nvim
        blink-cmp
        indent-blankline-nvim
      ];

      initLua = ''
        vim.opt.linebreak = true

        vim.opt.number = true
        vim.opt.relativenumber = true

        vim.opt.list = true

        vim.opt.expandtab = true
        vim.opt.shiftwidth = 2
        vim.opt.tabstop = 2
        vim.opt.softtabstop = 2

        require("ibl").setup({
          indent = { char = "|" },
        })

        require('blink.cmp').setup({
          sources = {
            default = { 'lsp', 'path' },
          },
          keymap = { preset = 'default' },
        })

        require("telescope").setup({})
      '';
    };
  };
}
