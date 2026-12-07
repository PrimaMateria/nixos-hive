#
# █▄█ ▄▀▄ █▄ ▄█ ██▀
# █ █ ▀▄▀ █ ▀ █ █▄▄ homeServer
#
{
  inputs,
  cell,
}: let
  inherit (inputs) nixpkgs;
  inherit (nixpkgs) lib;
  inherit (cell) bees cli dockerServices;
in {
  bee = bees.boot;
  imports = [
    cli.hive
    cli.shell
    cli.tmux
    cli.vcs
    cli.weechat
    dockerServices.traefik
    dockerServices.freshrss
    dockerServices.frirss
    dockerServices.matrix
    dockerServices.apps
    dockerServices.dhlpdfcleaner
    dockerServices.karakeep
    dockerServices.suwayomi
    dockerServices.booksync
    dockerServices.bookorbit
    dockerServices.calibreweb
    {
      home = {
        username = "primamateria";
        homeDirectory = "/home/primamateria";
        stateVersion = "22.05";
      };

      # Headless: nothing to play sounds on.
      primamateria.cli.claude.chimes.enable = false;

      primamateria.cli.tmux = {
        accent = "#ffff00";
        sessions = [
          {
            name = "space";
            type = "prefabs";
            windows = [
              "workbench"
              "monitoring"
              "nixos-hive"
              "neovim-nix"
              "blog"
            ];
          }
          {
            name = "docker";
            type = "custom";
            windows = ''
              - window_name: workbench
              - window_name: lazydocker
            '';
          }
        ];
      };
    }
  ];
}
