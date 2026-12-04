# Opens a git worktree of the current repo as a window of the current
# session: a shell on top, a second one collapsed to one line below it.
#
#   tmux-worktree <branch> <dir inside the repo> <session id>
#
# The worktree is a peer of the main checkout, ~/dev/<repo>-<task>, where
# <task> is the last segment of the branch name. A worktree that already
# exists is only opened. What a fresh worktree needs besides the checkout
# (dependencies, ignored files) is up to the repo: if its dev shell has a
# `worktree-init` command (dev-toolkit-nix adds one), it is run in the shell
# below.
{pkgs}:
pkgs.writeShellApplication {
  name = "tmux-worktree";
  runtimeInputs = [pkgs.git pkgs.tmux pkgs.direnv pkgs.coreutils pkgs.gnused];
  text = ''
    branch="''${1:-}"
    dir="''${2:-$PWD}"
    session="''${3:-}"

    fail() {
      tmux display-message "worktree: $1"
      exit 0
    }

    [ -n "$branch" ] || exit 0
    cd "$dir" || fail "cannot enter $dir"
    main="$(git worktree list --porcelain 2>/dev/null | sed -n '1s/^worktree //p')"
    [ -n "$main" ] || fail "$dir is not in a git repository"

    task="''${branch##*/}"
    target="$(dirname "$main")/$(basename "$main")-$task"

    if [ ! -e "$target" ]; then
      tmux display-message "worktree: creating $target"
      # Without the network the branch starts from what was fetched last.
      timeout 30 git -C "$main" fetch --quiet origin || true

      if git -C "$main" show-ref --verify --quiet "refs/heads/$branch"; then
        out="$(git -C "$main" worktree add "$target" "$branch" 2>&1)" || fail "$out"
      elif git -C "$main" show-ref --verify --quiet "refs/remotes/origin/$branch"; then
        out="$(git -C "$main" worktree add --track -b "$branch" "$target" "origin/$branch" 2>&1)" || fail "$out"
      else
        base="$(git -C "$main" symbolic-ref --quiet --short refs/remotes/origin/HEAD || echo HEAD)"
        out="$(git -C "$main" worktree add --no-track -b "$branch" "$target" "$base" 2>&1)" || fail "$out"
      fi
      fresh=1
    else
      [ -e "$target/.git" ] || fail "$target exists and is not a worktree"
      fresh=0
    fi

    # The same tracked .envrc as in the main checkout, already approved there.
    if [ -f "$target/.envrc" ]; then
      direnv allow "$target"
    fi

    top="$(tmux new-window -P -F '#{pane_id}' -t "$session:" -n "$task" -c "$target")"
    bottom="$(tmux split-window -v -d -l 1 -P -F '#{pane_id}' -t "$top" -c "$target")"

    # Typed into the shell, so that the direnv environment applies.
    if [ "$fresh" = 1 ]; then
      tmux send-keys -t "$bottom" -l 'command -v worktree-init >/dev/null && worktree-init'
      tmux send-keys -t "$bottom" Enter
    fi
  '';
}
