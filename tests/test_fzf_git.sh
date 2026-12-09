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

# fzf records what it is given, then previews the record for $PICK
shim fzf 'tr "\0" "\n" >"$TMP/files"
echo "${GIT_LITERAL_PATHSPECS-unset}" >"$TMP/literal"
for arg; do
  case $arg in enter:execute:*) GIT_PAGER=cat bash -c "${arg#enter:execute:}" >"$TMP/enter" ;; esac
done
while [ "$1" != --preview ]; do shift; done
path=$(grep -F -- "$PICK" "$TMP/files" | cut -d "$(printf "\037")" -f1)
cmd=$2 quoted="'\''$path'\''"
bash -c '"'"'bash -c "${1//\{1\}/$2}"'"'"' _ "$cmd" "$quoted" >"$TMP/preview"'

echo old >tracked && git add tracked && echo content >moved && git add moved
git commit -q -m files
echo new >tracked && git mv moved renamed && mkdir sub && echo fresh >'sub/a file'

previews() {
  (cd sub && PICK=$1 "$BIN/fzf-git" --files >/dev/null 2>&1 </dev/null)
  sed $'s/\033\\[[0-9;]*m//g' "$TMP/preview" | grep -qx -- "$2"
}
no_old_name() { ! grep -q $'^moved\x1f' "$TMP/files"; }
shows_stat() { grep -q "$1.*|.*+" "$TMP/files"; }
index_untouched() { [[ $(git status --porcelain -- sub) == '?? sub/' ]]; }

t "fzf-git previews a modified file" previews tracked '+new'
t "fzf-git previews an untracked file with a space" previews 'a file' '+fresh'
t "fzf-git drops a rename's old path" no_old_name
t "fzf-git shows a modified file's stat" shows_stat tracked
t "fzf-git shows an untracked file's stat" shows_stat 'a file'
t "fzf-git leaves the index alone" index_untouched
enter_shows() { sed $'s/\033\\[[0-9;]*m//g' "$TMP/enter" | grep -qx -- "$1"; }
t "fzf-git Enter diffs a modified file" enter_shows '+new'
t "fzf-git Enter diffs an untracked file too" enter_shows '+fresh'
# delta tui renders nothing when it inherits this
t "fzf-git keeps literal pathspecs out of the pager" grep -qx unset "$TMP/literal"

# fzf records which view each run opens
shim fzf 'cat >/dev/null
for arg; do
  case $arg in --input-label=*) echo "${arg#*=}" >>"$TMP/views" ;; esac
done'

opens() {
  local want=$1
  shift
  : >"$TMP/views"
  "$BIN/fzf-git" "$@" >/dev/null 2>&1 </dev/null
  [[ $(paste -sd, "$TMP/views") == "$want" ]]
}

t "fzf-git starts on changed files, then the log" opens 'Changed Files,Search Commit'
t "fzf-git goes straight to the log given log args" opens 'Search Commit' -n 1
git add -A && git commit -q -m clean
t "fzf-git goes straight to the log in a clean tree" opens 'Search Commit'

shim fzf 'tr "\0" "\n" >"$TMP/files"'
says_clean() {
  "$BIN/fzf-git" --files >/dev/null 2>&1 </dev/null
  grep -q $'^\x1fnothing to commit, working tree clean$' "$TMP/files"
}
t "fzf-git shows git's status message when nothing changed" says_clean

# fzf hands Enter the selected log line in a file, for {+f}
shim fzf 'esc=$(printf "\033")
lines=$(sed "s/$esc\\[[0-9;]*m//g")
printf "%s\n" "$lines" | grep -F -- "$PICK" | head -1 >"$TMP/sel"
for arg; do
  case $arg in
  enter:execute:*) bash -c '"'"'cmd=${1//\{+f\}/$2}; GIT_PAGER=cat bash -c "$cmd"'"'"' _ "${arg#enter:execute:}" "$TMP/sel" >"$TMP/enter" 2>&1 ;;
  esac
done'

# a hash-like word in the subject is not a second selected commit
git commit -q --allow-empty -m 'vim-patch:abcdef1: fix docs'
shows_one_commit() {
  PICK='vim-patch:abcdef1' "$BIN/fzf-git" -n 5 >/dev/null 2>&1 </dev/null
  [[ $(grep -c '^commit ' "$TMP/enter") == 1 ]]
}
t "fzf-git treats a hash in the subject as part of one commit" shows_one_commit
exit $FAILED
