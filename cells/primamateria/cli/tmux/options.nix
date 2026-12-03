{
  inputs,
  cell,
}: let
  inherit (inputs.nixpkgs) lib;
in {
  primamateria.cli.tmux = {
    sessions = lib.mkOption {
      type = lib.types.listOf (lib.types.attrs);
    };

    # Brand color of the machine, as a tmux color. Mirrors `accent` in the
    # Windows bar config (~/.glzr zebar/bar/hosts.json), which Nix cannot read.
    accent = lib.mkOption {
      type = lib.types.str;
      default = "#00ADDF";
    };

    # Borders and text that should sit back (komorebi's unfocused border).
    muted = lib.mkOption {
      type = lib.types.str;
      default = "#a1a1a1";
    };
  };
}
