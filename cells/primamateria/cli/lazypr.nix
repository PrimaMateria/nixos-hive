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
    # Claude reads the code around a PR from the local clone at ~/dev/<repo slug>.
    claude.checkouts = "~/dev";
  };
  # How Claude explains a PR (the c key). lazypr adds where the PR files are and
  # the read-only rule itself, so this holds only the instructions.
  xdg.configFile."lazypr/prompt.md".source = ./__lazypr-prompt.md;
  # How Claude reviews a PR (the v key); lazypr adds the format the review comes in.
  xdg.configFile."lazypr/review.md".source = ./__lazypr-review.md;
}
