#             ██
#       ██  ██████  ██
#     ██      ██      ██
#   ██  ██    ██    ██  ██
#         ██  ██  ██
#   ██      ██████      ██
# ██████████████████████████
#   ██      ██████      ██
#         ██  ██  ██
#   ██  ██    ██    ██  ██
#     ██      ██      ██
#       ██  ██████  ██
#             ██
{
  description = "PrimaMateria's NixOS configuration";

  outputs = {
    self,
    nixpkgs,
    haumea,
    ...
  } @ inputs: let
    grown = import ./lib/grow.nix {
      inherit (nixpkgs) lib;
      inherit nixpkgs haumea inputs;
      cellsFrom = ./cells;
      systems = ["x86_64-linux"];
      nixpkgsConfig = {allowUnfree = true;};
    };
  in {
    # sudo nixos-rebuild switch --flake .#primamateria-gg
    # sudo nixos-rebuild dry-activate --flake .#primamateria-mentat --show-trace --option eval-cache false
    inherit (grown) nixosConfigurations;

    # nix build .#homeConfigurations.primamateria-gg.activationPackage
    # ./result/activate
    inherit (grown) homeConfigurations;
  };

  nixConfig = {
    extra-experimental-features = ["nix-command" "flakes"];
    extra-substituters = ["https://cache.numtide.com"];
    extra-trusted-public-keys = ["niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g="];
    allowUnfree = true;
  };

  # Framework inputs
  inputs = {
    # nixos-unstable only advances once Hydra has built it, so it's in the binary
    # cache; `master` isn't. Every project flake follows this rev via the registry.
    nixpkgs-unstable.url = "github:nixos/nixpkgs/nixos-unstable";
    nixpkgs.follows = "nixpkgs-unstable";

    home-manager = {
      url = "github:nix-community/home-manager/master";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    wsl = {
      url = "github:nix-community/NixOS-WSL";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    haumea = {
      url = "github:nix-community/haumea";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  # My inputs
  inputs = {
    llm-agents = {
      url = "github:numtide/llm-agents.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    claude-tmux-sidebar = {
      url = "github:PrimaMateria/claude-tmux-sidebar/session-meta";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Private: Claude Code plugin with the end-of-turn game sounds.
    claude-chimes = {
      url = "git+ssh://git@github.com/PrimaMateria/claude-chimes.git";
      flake = false;
    };

    zhongwen = {
      url = "github:PrimaMateria/zhongwen";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    lazyjira = {
      url = "github:textfuel/lazyjira";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # No-build static HTML game; served as-is from its source tree.
    kpop-game = {
      url = "github:PrimaMateria/kpop-game";
      flake = false;
    };
  };
}
