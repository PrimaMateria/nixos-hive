# Node / npm / npx

- Node is not installed globally. Run any node, npm or npx command through the dev toolkit devshell:
  `nix develop github:primamateria/dev-toolkit-nix#react --no-write-lock-file --command <cmd>`
- Keep `--no-write-lock-file`: without it, `nix develop` fails because the flake tries to update its lock file.
