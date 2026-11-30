# hive-repos: keep ~/dev in line with the repositories listed in
# __repoList.nix (personal) and secrets.wokwok.repos (work). Clones are done on
# demand (never during activation), so a fresh machine needs SSH keys in place
# before running `hive-repos sync`.
{workRepos}: {
  lib,
  pkgs,
  config,
  ...
}: let
  cfg = config.primamateria.cli.vcs.repos;
  repoList = import ./__repoList.nix // {work = workRepos;};

  groupNames = lib.concatMap (top: map (sub: "${top}.${sub}") (lib.attrNames repoList.${top})) (lib.attrNames repoList);

  selected = lib.foldl' (acc: group: acc // lib.attrByPath (lib.splitString "." group) {} repoList) {} cfg.groups;

  manifest = pkgs.writeText "hive-repos.tsv" (
    lib.concatStrings (lib.mapAttrsToList (name: url: "${name}\t${url}\n") selected)
  );

  hiveRepos = pkgs.writeShellApplication {
    name = "hive-repos";
    runtimeInputs = [pkgs.git pkgs.git-crypt pkgs.coreutils pkgs.util-linux pkgs.gnugrep pkgs.jq];
    text = ''
      DEV="''${HIVE_REPOS_DIR:-$HOME/dev}"
      KEYCHAIN="''${HIVE_REPOS_KEYCHAIN:-$DEV/keychain}"
      MANIFEST=${manifest}

      usage() {
        cat <<EOF
      Usage: hive-repos <command>

        status   show missing repos and local-only work (default)
        sync     clone missing repos into $DEV, allow their .envrc and
                 git-crypt unlock them with $KEYCHAIN/<repo>.key
        list     print the repos enabled for this host
        flakes [sync]
                 compare each $DEV/*/flake.lock's nixpkgs with the registry's
                 (= the hive's locked rev); 'sync' re-locks the stale ones that
                 follow the registry (inputs.nixpkgs.url = "nixpkgs")
      EOF
      }

      cmd_list() {
        column -t -s $'\t' "$MANIFEST"
      }

      # A repo is locked when it has git-crypt attributes but no key installed.
      is_locked() {
        grep -qs "filter=git-crypt" "$1/.gitattributes" &&
          [ ! -e "$(git -C "$1" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)/git-crypt/keys/default" ]
      }

      cmd_sync() {
        mkdir -p "$DEV"
        local cloned=0 unlocked=0 failed=0
        while IFS=$'\t' read -r name url; do
          local dir="$DEV/$name"
          if [ ! -e "$dir" ]; then
            echo "==> cloning $name"
            if git clone "$url" "$dir"; then
              cloned=$((cloned + 1))
              if [ -f "$dir/.envrc" ] && command -v direnv >/dev/null; then
                direnv allow "$dir"
              fi
            else
              echo "!! failed to clone $name ($url)" >&2
              failed=$((failed + 1))
              continue
            fi
          fi

          local key="$KEYCHAIN/$name.key"
          if [ -f "$key" ] && is_locked "$dir"; then
            echo "==> unlocking $name"
            if git -C "$dir" crypt unlock "$key"; then
              unlocked=$((unlocked + 1))
            else
              echo "!! failed to unlock $name (working tree must be clean)" >&2
              failed=$((failed + 1))
            fi
          fi
        done <"$MANIFEST"
        echo "cloned: $cloned, unlocked: $unlocked, failed: $failed"
        [ "$failed" -eq 0 ]
      }

      cmd_status() {
        local -A listed=()
        while IFS=$'\t' read -r name url; do
          listed[$name]=1
          local dir="$DEV/$name"
          if [ ! -e "$dir" ]; then
            printf '%-40s MISSING\n' "$name"
            continue
          fi
          local notes=()
          local dirty unpushed stashes worktrees
          dirty=$(git -C "$dir" status --porcelain | wc -l)
          unpushed=$(git -C "$dir" log --branches --not --remotes --oneline | wc -l)
          stashes=$(git -C "$dir" stash list | wc -l)
          worktrees=$(($(git -C "$dir" worktree list | wc -l) - 1))
          [ "$dirty" -gt 0 ] && notes+=("dirty=$dirty")
          [ "$unpushed" -gt 0 ] && notes+=("unpushed=$unpushed")
          [ "$stashes" -gt 0 ] && notes+=("stash=$stashes")
          [ "$worktrees" -gt 0 ] && notes+=("worktrees=$worktrees")
          is_locked "$dir" && notes+=("git-crypt-locked")
          [ "$(git -C "$dir" remote get-url origin 2>/dev/null)" != "$url" ] && notes+=("origin-differs")
          [ ''${#notes[@]} -gt 0 ] && printf '%-40s %s\n' "$name" "''${notes[*]}"
        done <"$MANIFEST"

        # git repos in ~/dev that are not part of this host's list
        for dir in "$DEV"/*/; do
          local name
          name=$(basename "$dir")
          [ -e "$dir/.git" ] || continue
          [ -n "''${listed[$name]:-}" ] && continue
          printf '%-40s UNLISTED\n' "$name"
        done
      }

      # nixpkgs rev the `nixpkgs` registry entry resolves to (set by the hive).
      registry_rev() {
        nix flake metadata nixpkgs --json 2>/dev/null | jq -r '.locked.rev // empty'
      }

      # Prints "<kind>\t<rev>\t<original>" for a flake.lock's root nixpkgs input.
      # kind: registry (url = "nixpkgs"), pinned (anything else), none.
      lock_nixpkgs() {
        jq -r '
          (.nodes.root.inputs.nixpkgs // empty) as $n
          | if ($n | type) != "string" then "none\t-\t-"
            else .nodes[$n] as $node
            | (if $node.original.type == "indirect" and $node.original.id == "nixpkgs"
               then "registry" else "pinned" end) as $kind
            | ($node.original | if .type == "indirect" then .id
                else "\(.type):\(.owner // "")/\(.repo // "")\(if .ref then "/" + .ref else "" end)" end) as $orig
            | "\($kind)\t\($node.locked.rev // "-")\t\($orig)"
            end
        ' "$1"
      }

      cmd_flakes() {
        local target
        target=$(registry_rev)
        if [ -z "$target" ]; then
          echo "!! could not resolve the nixpkgs registry entry" >&2
          exit 1
        fi
        echo "registry nixpkgs: ''${target:0:12}"
        local synced=0 failed=0
        for lock in "$DEV"/*/flake.lock; do
          [ -e "$lock" ] || continue
          local dir name kind rev orig state
          dir=$(dirname "$lock")
          name=$(basename "$dir")
          IFS=$'\t' read -r kind rev orig < <(lock_nixpkgs "$lock")
          [ "$kind" = none ] && continue
          if [ "$rev" = "$target" ]; then state=ok; else state=stale; fi
          if [ "$kind" = pinned ]; then
            # deliberate deviation: report, never touch
            printf '%-40s pinned  %s  %s\n' "$name" "''${rev:0:12}" "$orig"
            continue
          fi
          if [ "$state" = ok ]; then
            [ "''${1:-}" = sync ] || printf '%-40s ok      %s\n' "$name" "''${rev:0:12}"
            continue
          fi
          if [ "''${1:-}" = sync ]; then
            echo "==> re-locking $name (''${rev:0:12} -> ''${target:0:12})"
            if (cd "$dir" && nix flake update nixpkgs); then
              synced=$((synced + 1))
            else
              echo "!! failed to re-lock $name" >&2
              failed=$((failed + 1))
            fi
          else
            printf '%-40s STALE   %s\n' "$name" "''${rev:0:12}"
          fi
        done
        if [ "''${1:-}" = sync ]; then
          echo "re-locked: $synced, failed: $failed (commit the flake.lock changes yourself)"
          [ "$failed" -eq 0 ]
        fi
      }

      case "''${1:-status}" in
        status) cmd_status ;;
        sync) cmd_sync ;;
        list) cmd_list ;;
        flakes) cmd_flakes "''${2:-}" ;;
        -h | --help | help) usage ;;
        *)
          usage >&2
          exit 1
          ;;
      esac
    '';
  };
in {
  options.primamateria.cli.vcs.repos.groups = lib.mkOption {
    type = lib.types.listOf (lib.types.enum groupNames);
    default = [];
    example = ["personal.tmux" "personal.extra"];
    description = "Groups from __repoList.nix that hive-repos manages on this host.";
  };

  config.home.packages = [hiveRepos];
}
