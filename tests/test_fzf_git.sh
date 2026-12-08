#!/usr/bin/env bash
# shellcheck disable=SC2329,SC2317,SC2016
source "$(dirname "$0")/lib.sh"

export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
unset GIT_DIR GIT_WORK_TREE

git init -q -b main "$TMP/origin"
git -C "$TMP/origin" commit -q --allow-empty -m one
git -C "$TMP/origin" branch feature/x
git clone -q "$TMP/origin" "$TMP/repo"
cd "$TMP/repo" || exit 1

# fzf picks the line whose full ref is $PICK
shim fzf 'tee "$TMP/refs" | grep "^$PICK "'

switches_to() {
  PICK=$1 "$BIN/fzf-git" --branches >/dev/null 2>&1 </dev/null
  [[ $(git branch --show-current) == "$2" ]]
}

tracks() { [[ $(git rev-parse --abbrev-ref '@{upstream}') == "$1" ]]; }
no_remote_head() { ! grep -q '^refs/remotes/origin/HEAD ' "$TMP/refs"; }

t "fzf-git tracks a remote-only branch" switches_to refs/remotes/origin/feature/x feature/x
t "fzf-git sets its upstream" tracks origin/feature/x
t "fzf-git switches to a local branch" switches_to refs/heads/main main
t "fzf-git reuses the local branch of a remote one" switches_to refs/remotes/origin/feature/x feature/x
t "fzf-git hides the remote HEAD" no_remote_head
exit $FAILED
