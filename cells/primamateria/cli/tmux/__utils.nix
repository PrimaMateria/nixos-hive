{lib}:
with lib;
with builtins; {
  # Function that generates YAML files describing a tmux session that can be
  # loaded by tmuxp.
  #
  # Types of spec:
  #   - prefabs: session with prefabricated windows
  #   - project: creates session with one accordion window "main" in specified path
  #   - accordion: one accordion window per { name, dir } in windows
  #   ~ custom: allows to specify fully customized windows list
  #
  # Each name of the session is prefixed with F-key. Tmux has binds that
  # activate a session that name starts with the F-key. F-keys used in this
  # function start with F1 and increase based on the index of spec in the list.
  generateTmuxpConfigs = sessions: let
    prefabs = {
      nixos-hive = ''
        - window_name: nixos-hive
          start_directory: ~/dev/nixos-hive/
      '';
      nixos = ''
        - window_name: nixos
          start_directory: ~/dev/nixos/
      '';
      neovim-nix = ''
        - window_name: neovim
          start_directory: ~/dev/neovim-nix/
      '';
      startpages = ''
        - window_name: startpages
          start_directory: ~/dev/startpages/
      '';
      weechat = ''
        - window_name: weechat
          start_directory: ~/
          panes:
            - echo weechat
      '';
      qmk = ''
        - window_name: qmk
          start_directory: ~/dev/qmk_firmware/keyboards/ferris
      '';
      zmk = ''
        - window_name: zmk
          start_directory: ~/dev/zmk-config/
      '';
      monitoring = ''
        - window_name: monitoring
          panes:
            - top
      '';
      workbench = ''
        - window_name: workbench
      '';
      blog = ''
        - window_name: blog
          start_directory: ~/dev/blog/
      '';
      dev-toolkit-nix = ''
        - window_name: dev-toolkit-nix
          start_directory: ~/dev/dev-toolkit-nix
      '';
    };

    # A window of two stacked shells, the lower one collapsed to a single line
    # (prefix+Space swaps them). tmuxp has no pane sizes, so the lower shell
    # collapses itself. printenv, because tmuxp would replace $TMUX_PANE with
    # the pane tmuxp itself was started from.
    accordionWindow = {
      name,
      dir,
    }: ''
      - window_name: ${toJSON name}
        start_directory: ${dir}
        panes:
          - focus: true
          - shell_command: tmux resize-pane -t "$(printenv TMUX_PANE)" -y 1 && clear
    '';

    generatePrefabs = foldl (accumulator: window: accumulator + (getAttr window prefabs)) "";

    fkey = session:
      "F"
      + (toString (
        (lists.findFirstIndex (x: x.name == session.name) null sessions) + 1
      ));

    sessionName = session: "session_name: ${fkey session} ${session.name}";

    contentGenerators = {
      custom = session: ''
        ${sessionName session}
        windows:
        ${session.windows}
      '';
      project = session: ''
        ${sessionName session}
        windows:
        ${accordionWindow {
          name = "main";
          dir = session.dir;
        }}
      '';
      accordion = session: ''
        ${sessionName session}
        windows:
        ${concatStrings (map accordionWindow session.windows)}
      '';
      prefabs = session: ''
        ${sessionName session}
        windows:
        ${generatePrefabs session.windows}
      '';
    };

    generateContent = session: (getAttr session.type contentGenerators) session;
  in
    pipe sessions [
      (map (session: {
        name = "tmuxp/${session.name}.yml";
        value = {
          text = generateContent session;
        };
      }))
      listToAttrs
    ];

  # Picks names from the provided sessions and joins them space separated into
  # one string. Each name is shell-quoted so names containing spaces (e.g.
  # "space station") are passed to tmuxp as a single argument.
  generateTmuxpLoadArgs = foldl (acc: session: acc + " ${escapeShellArg session.name}") "";
}
