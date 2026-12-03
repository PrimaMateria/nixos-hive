# lazypr (~/dev/lazypr): TUI overview of Bitbucket pull requests. The binary
# comes from the repo's own flake (direnv); this only provides config.
{
  inputs,
  cell,
}: let
  inherit (inputs) nixpkgs;
  inherit (cell.secrets.wokwok) lazypr;
in {
  xdg.configFile."lazypr/config.yaml".source = (nixpkgs.formats.yaml {}).generate "lazypr-config.yaml" {
    inherit (lazypr) bitbucket openCommand;
  };
}
