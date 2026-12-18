# Claude Code: package, the settings every machine shares, the status line and
# the chimes plugin.
#
# settings.json stays a writable file: the keys below are merged into it on
# every activation and win over what is there; all other keys are left alone.
# Dropping a key here does not remove it from the file.
#
# The chimes plugin is a private repo fetched over ssh. On a machine whose
# GitHub key is not installed yet, the first build needs:
#   GIT_SSH_COMMAND="ssh -i cells/primamateria/secrets/ssh-keys/github.com" hive-reload-home
{
  inputs,
  cell,
  config,
  ...
}: let
  inherit (inputs) nixpkgs llm-agents claude-chimes;
  inherit (nixpkgs) lib;

  cfg = config.primamateria.cli.claude;

  statusline = nixpkgs.writeShellScript "claude-statusline" ''
    export PATH=${lib.makeBinPath (with nixpkgs; [jq coreutils gawk util-linux findutils])}:$PATH
    ${lib.optionalString cfg.chimes.enable "export CHIME_BADGE=${claude-chimes}/bin/chime-badge.sh"}
    exec ${nixpkgs.bash}/bin/bash ${./statusline.sh}
  '';
in {
  config = lib.mkMerge [
    {
      programs.claude-code = {
        enable = true;
        package = llm-agents.packages.${nixpkgs.system}.claude-code;
        mutableSettings = true;

        # Global memory: every .md in ./__rules is linked into ~/.claude/rules/
        # and loaded in every session. One file per topic; edit here, not there.
        rulesDir = ./__rules;

        settings = {
          statusLine = {
            type = "command";
            command = "${statusline}";
          };

          editorMode = "vim";
          theme = "dark";
          tui = "fullscreen";

          # Hooks that feed the tmux sidebar (cli/tmux).
          extraKnownMarketplaces.torikatsupg.source = {
            source = "github";
            repo = "torikatsupg/claude-tmux-sidebar";
            ref = "v0.13.0";
          };
          enabledPlugins."tmux-sidebar@torikatsupg" = true;
        };
      };

      # Only the overrides: these are added on top of the defaults, and null
      # unbinds a default. Read-only, so /keybindings cannot edit it.
      home.file."${config.programs.claude-code.configDir}/keybindings.json" = {
        force = true;
        text = builtins.toJSON {
          "$schema" = "https://www.schemastore.org/claude-code-keybindings.json";
          "$docs" = "https://code.claude.com/docs/en/keybindings";
          bindings = [
            # Arrows scroll the conversation instead of walking the history.
            {
              context = "Chat";
              bindings = {
                up = null;
                down = null;
              };
            }
            {
              context = "Scroll";
              bindings = {
                up = "scroll:lineUp";
                down = "scroll:lineDown";
              };
            }
            # ctrl+y accepts wherever ctrl+n / ctrl+p navigate.
            {
              context = "Select";
              bindings."ctrl+y" = "select:accept";
            }
            {
              context = "Settings";
              bindings."ctrl+y" = "select:accept";
            }
            {
              context = "Autocomplete";
              bindings."ctrl+y" = "autocomplete:accept";
            }
            {
              context = "Confirmation";
              bindings."ctrl+y" = "confirm:yes";
            }
          ];
        };
      };
    }

    (lib.mkIf cfg.chimes.enable {
      programs.claude-code.plugins.chimes = "${claude-chimes}";

      xdg.configFile = {
        "claude-chimes/config".text = ''
          player=${cfg.chimes.player}
        '';
        # A fixed path for the tmux sidebar.
        "claude-chimes/badges.tsv".source = "${claude-chimes}/badges.tsv";
      };
    })
  ];
}
