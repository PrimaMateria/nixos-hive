# Git worktrees as windows of a tmux session.
#
#   tmux-worktree open <branch> <dir inside the repo> <session id>
#   tmux-worktree ask-remove <dir inside the worktree> <client>
#   tmux-worktree remove <worktree>
#
# open: opens a worktree of the repo as a window of the session, a shell on
# top and a second one collapsed to one line below it. The worktree is a peer
# of the main checkout, ~/dev/<repo>-<task>, where <task> is the last segment
# of the branch name. A worktree that already exists is only opened. What a
# fresh worktree needs besides the checkout (dependencies, ignored files) is
# up to the repo: if its dev shell has a `worktree-init` command
# (dev-toolkit-nix adds one), it is run in the shell below.
#
# ask-remove: asks the client to confirm, saying what would be lost, then
# runs remove: closes every window with a pane inside the worktree, deletes
# the worktree and its branch.
{pkgs}:
pkgs.writeShellApplication {
  name = "tmux-worktree";
  runtimeInputs = [pkgs.git pkgs.tmux pkgs.direnv pkgs.coreutils pkgs.gnused pkgs.gawk];
  text = ''
    fail() {
      tmux display-message "worktree: $1"
      exit 0
    }

    main_of() {
      git -C "$1" worktree list --porcelain 2>/dev/null | sed -n '1s/^worktree //p'
    }

    open() {
      branch="''${1:-}"
      dir="''${2:-$PWD}"
      session="''${3:-}"

      [ -n "$branch" ] || exit 0
      main="$(main_of "$dir")"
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
    }

    ask_remove() {
      dir="''${1:-$PWD}"
      client="''${2:-}"

      target="$(git -C "$dir" rev-parse --show-toplevel 2>/dev/null)" || fail "$dir is not in a git repository"
      main="$(main_of "$target")"
      [ "$target" != "$main" ] || fail "this is the main checkout, not a worktree"

      branch="$(git -C "$target" rev-parse --abbrev-ref HEAD)"
      changes="$(git -C "$target" status --porcelain | wc -l)"
      # Commits that are on no other branch and no remote: gone with the branch.
      unique="$(git -C "$target" rev-list --count HEAD --not --exclude="$branch" --branches --remotes)"

      lost=""
      [ "$changes" = 0 ] || lost="$changes uncommitted changes"
      [ "$unique" = 0 ] || lost="''${lost:+$lost, }$unique commits that are nowhere else"

      tmux confirm-before -t "$client" \
        -p "Remove worktree $(basename "$target") and branch $branch? ''${lost:+LOST: $lost. }(y/n)" \
        "run-shell -b \"$0 remove '$target'\""
    }

    remove() {
      target="$1"
      main="$(main_of "$target")"
      [ -n "$main" ] && [ "$target" != "$main" ] || fail "$target is not a worktree"
      branch="$(git -C "$target" rev-parse --abbrev-ref HEAD)"

      # Every window with a pane inside the worktree.
      tmux list-panes -a -F '#{window_id} #{pane_current_path}' \
        | awk -v t="$target" '{ id = $1; sub(/^[^ ]+ /, ""); if ($0 == t || index($0, t "/") == 1) print id }' \
        | sort -u \
        | while read -r window; do tmux kill-window -t "$window"; done

      out="$(git -C "$main" worktree remove --force "$target" 2>&1)" || fail "$out"
      if [ "$branch" != HEAD ]; then
        out="$(git -C "$main" branch -D "$branch" 2>&1)" || fail "$out"
      fi
      tmux display-message "worktree: removed $(basename "$target") and branch $branch"
    }

    command="''${1:-}"
    shift || true
    case "$command" in
      open) open "$@" ;;
      ask-remove) ask_remove "$@" ;;
      remove) remove "$@" ;;
      *) fail "unknown command '$command'" ;;
    esac
  '';
}
