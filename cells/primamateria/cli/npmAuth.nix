{
  inputs,
  cell,
}: let
  inherit (cell) secrets;
in {
  # dev-toolkit-nix's node profile builds ~/.npm-global/.npmrc at shell start
  # from its public registry config plus this file, if it exists.
  xdg.configFile."dev-toolkit-nix/npmrc-auth".text = ''
    ${secrets.wokwok.gheNpmAuth}
  '';
}
