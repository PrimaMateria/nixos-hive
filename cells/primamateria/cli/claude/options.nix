{
  inputs,
  cell,
}: let
  inherit (inputs.nixpkgs) lib;
in {
  primamateria.cli.claude.chimes = {
    # Game sound when Claude finishes a turn, plus the game badge in the
    # status line and the tmux sidebar.
    enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
    };

    # auto | powershell | pw-play | paplay | bell | none, or any command; it
    # is run with the .wav path appended. `auto` takes powershell.exe on WSL,
    # then pw-play, then paplay, then the terminal bell.
    player = lib.mkOption {
      type = lib.types.str;
      default = "auto";
    };
  };
}
