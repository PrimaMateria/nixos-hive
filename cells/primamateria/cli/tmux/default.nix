{
  inputs,
  cell,
  config,
  pkgs,
  ...
}: let
  inherit (inputs) nixpkgs;
  inherit (nixpkgs) lib;

  utils = import ./__utils.nix {
    inherit lib;
    accordionCollapse = "${accordion}/bin/tmux-accordion-collapse";
  };

  cfg = config.primamateria.cli.tmux;

  worktree = import ./__worktree.nix {inherit pkgs;};

  # Gives all the height to the top pane of the stack the calling pane is in,
  # which leaves a single line to each pane below it.
  accordion = pkgs.writeShellApplication {
    name = "tmux-accordion-collapse";
    runtimeInputs = [pkgs.tmux pkgs.gawk pkgs.coreutils];
    text = ''
      left="$(tmux display-message -p -t "$TMUX_PANE" '#{pane_left}')"
      top="$(tmux list-panes -t "$TMUX_PANE" -F '#{pane_left} #{pane_top} #{pane_id}' \
        | awk -v left="$left" '$1 == left' | sort -k2n | head -n1 | cut -d' ' -f3)"
      tmux resize-pane -t "$top" -y 100%
    '';
  };

  # tmuxp 1.73.0 pins libtmux~=0.60.0 but nixpkgs provides 0.61.0; patch the constraint away
  tmuxpFixed = pkgs.tmuxp.overridePythonAttrs (old: {
    postPatch =
      (old.postPatch or "")
      + ''
        substituteInPlace pyproject.toml --replace "libtmux~=0.60.0" "libtmux>=0.60.0"
      '';
  });
in {
  config = {
    xdg.configFile = utils.generateTmuxpConfigs cfg.sessions;

    home.packages = [tmuxpFixed];

    programs.bash.shellAliases = {
      tmux-load = "tmuxp load ${utils.generateTmuxpLoadArgs cfg.sessions}";
    };

    programs.tmux = {
      enable = true;
      baseIndex = 1;
      clock24 = true;
      customPaneNavigationAndResize = true;
      keyMode = "vi";
      mouse = true;
      plugins = [
        {
          plugin = nixpkgs.tmuxPlugins.extrakto;
          extraConfig = ''
            set -g @extrakto_key e
            set -g @extrakto_copy_key enter
            set -g @extrakto_insert_key tab
          '';
        }
        {
          # Sidebar listing every Claude Code session: prefix+b sidebar,
          # prefix+B popup, prefix+C-n / C-p next / previous Claude that is
          # done or waiting. The hooks that feed it are installed from
          # inside Claude Code:
          #   /plugin marketplace add torikatsupg/claude-tmux-sidebar#v0.13.0
          #   /plugin install tmux-sidebar@torikatsupg
          plugin = inputs.claude-tmux-sidebar.packages.${nixpkgs.system}.tmux-plugin;
          # Tag each Claude row with its sound pack, drawn like the status
          # line badge. Both files belong to the chimes plugin (cli/claude):
          # chime-pick.sh writes the sessions, badges.tsv has the looks.
          extraConfig = ''
            set -g @cts_tags "${config.xdg.stateHome}/claude-chimes/sessions.tsv"
            set -g @cts_tag_styles "${config.xdg.configHome}/claude-chimes/badges.tsv"
            set -g @cts_width 40
            set -g @cts_default on
            set -g @cts_color_accent "${cfg.accent}"
          '';
        }
      ];
      extraConfig = ''
        set -g status 2
        set -g status-format[1] ""

        set -g status-position top
        set -g display-time 5000
        set -g focus-events on
        set -sg escape-time 10
        set -g renumber-windows on
        set -g default-terminal "tmux-256color"
        set -as terminal-features ',xterm-256color:RGB:cstyle:sync'

        set -g status-style bg=terminal
        set -g status-style fg=white
        # The session name is left out: the Claude sidebar lists the sessions.
        set -g status-left ""
        set -g status-right "#{?client_prefix,#[bg=${cfg.accent}#,fg=black#,bold] ^B #[default] ,}#{?pane_in_mode,#[bg=${cfg.accent}#,fg=black#,bold] Copy #[default] ,}#[fg=${cfg.muted}][#H]"

        set -g status-justify 'absolute-centre'
        set -g window-status-format "#{window_index}.#{window_name}"
        set -g window-status-style "bg=default"
        set -g window-status-current-format "#{window_index}.#{window_name}"
        set -g window-status-current-style "fg=${cfg.accent},bold"
        set -g window-status-separator '  '

        set -g pane-active-border-style "fg=${cfg.accent}"
        set -g pane-border-style "fg=${cfg.muted}"
        set -g pane-border-indicators arrows
        # Inactive panes get a background darker than gruvbox hard, the same
        # shade nvim gives its inactive windows. nvim paints its own
        # background, so it dims itself on FocusLost (neovim-nix, nvim-window-dim.lua). The
        # active style is drawn over window-style, hence the explicit reset.
        set -g window-style "bg=#141617"
        set -g window-active-style "bg=terminal"
        set -g mode-style "bg=${cfg.accent},fg=black"
        set -g message-style "bg=${cfg.accent},fg=black"
        set -g message-command-style "bg=black,fg=${cfg.accent}"

        bind -T copy-mode-vi 'v' send -X begin-selection
        bind -T copy-mode-vi 'y' send -X copy-selection-and-cancel

        bind Tab choose-tree -sZ
        bind Enter new-session -s 'F#{e|+:1,#{s/\$//:#{next_session_id}}}'
        bind X confirm-before -p "Kill #S (y/n)?" "run-shell 'tmux switch-client -p \\\; kill-session -t \"#S\"'"

        # A task in a worktree of its own: picks an existing branch, or names a
        # new one, then opens the worktree as a window of this session (see
        # __worktree.nix). Q is the way back: after a confirmation it closes
        # the windows of the worktree the current pane is in, and removes the
        # worktree and its branch.
        # display-popup does not expand formats in its command; run-shell does.
        bind W run-shell -b "tmux display-popup -E -w 60% -h 50% -T ' worktree ' \"${worktree}/bin/tmux-worktree pick '#{pane_current_path}' '#{session_id}'\""
        bind Q run-shell -b "${worktree}/bin/tmux-worktree ask-remove '#{pane_current_path}' '#{client_name}'"

        # Accordion: in a stack of panes, move to the next one down (from the
        # last one back to the top) and give it all the height, which leaves a
        # single line to each of the others.
        bind Space if -F '#{&&:#{pane_at_top},#{pane_at_bottom}}' \
          'display-message "no pane above or below"' \
          'select-pane -D ; resize-pane -y 100%'

        bind % split-window -h -c '#{pane_current_path}'
        bind '"' split-window -v -c '#{pane_current_path}'

        is_vim="ps -o state= -o comm= -t '#{pane_tty}' | grep -iqE '^[^TXZ ]+ +(\\S+\\/)?g?(view|n?nvim?x?)(diff)?$'"
        bind -n C-w if-shell "$is_vim" "send-keys C-w" "switch-client -T navigator"
        bind -T navigator h select-pane -L
        bind -T navigator j select-pane -D
        bind -T navigator k select-pane -U
        bind -T navigator l select-pane -R

        set -g history-limit 50000
        set -g pane-base-index 1
        bind BSpace last-window

        bind -n F1 if-shell 'tmux has-session -t F1' 'switch-client -t F1'
        bind -n F2 if-shell 'tmux has-session -t F2' 'switch-client -t F2'
        bind -n F3 if-shell 'tmux has-session -t F3' 'switch-client -t F3'
        bind -n F4 if-shell 'tmux has-session -t F4' 'switch-client -t F4'
        bind -n F5 if-shell 'tmux has-session -t F5' 'switch-client -t F5'
        bind -n F6 if-shell 'tmux has-session -t F6' 'switch-client -t F6'
        bind -n F7 if-shell 'tmux has-session -t F7' 'switch-client -t F7'
        bind -n F8 if-shell 'tmux has-session -t F8' 'switch-client -t F8'
        bind -n F9 if-shell 'tmux has-session -t F9' 'switch-client -t F9'
        bind -n F10 if-shell 'tmux has-session -t F10' 'switch-client -t F10'
        bind -n F11 if-shell 'tmux has-session -t F11' 'switch-client -t F11'
        bind -n F12 if-shell 'tmux has-session -t F12' 'switch-client -t F12'
      '';
    };
  };
}
