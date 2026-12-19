#!/usr/bin/env bash
# shellcheck disable=SC2329,SC2317,SC2016
source "$(dirname "$0")/lib.sh"

# -r takes a value that starts with a dash
r_accepts_dash_value() { [[ $(<"$TMP/prerg") == *--pre-glob=x* ]]; }

# the fzf query files live in a private dir that is removed on exit
tmp_dir_is_private_and_removed() {
  local d
  d=$(<"$TMP/fztmp")
  [[ -n $d && ! -d $d ]]
}

shim fzf 'printf "%s" "$_FZ_PRE_RG_STR" >"$TMP/prerg"; printf "%s" "$_FZ_TMP" >"$TMP/fztmp"'
"$BIN/fz" -r --pre-glob=x pattern "$TMP" >/dev/null 2>&1
t "fz -r accepts a value starting with a dash" r_accepts_dash_value
t "fz uses a private temp dir and removes it" tmp_dir_is_private_and_removed

# a relative path is made absolute, as rg_search cd's into each folder
relative_path_is_absolute() { [[ $(<"$TMP/folders") == "$TMP/sub " ]]; }
no_such_dir_is_rejected() { ! "$BIN/fz" pattern "$TMP/missing" >/dev/null 2>&1; }

mkdir "$TMP/sub"
shim fzf 'printf "%s" "$_FZ_FOLDERS_STR" >"$TMP/folders"'
(cd "$TMP" && "$BIN/fz" pattern sub >/dev/null 2>&1)
t "fz makes a relative path absolute" relative_path_is_absolute
t "fz rejects a path that is not a directory" no_such_dir_is_rejected

# hidden files are searched only with -H
shim fzf 'printf "%s" "$_FZ_OPTS_STR" >"$TMP/opts"'
no_hidden_by_default() { [[ $(<"$TMP/opts") != *--hidden* ]]; }
h_adds_hidden() { [[ $(<"$TMP/opts") == *--hidden* ]]; }
"$BIN/fz" pattern "$TMP" >/dev/null 2>&1
t "fz skips hidden files by default" no_hidden_by_default
"$BIN/fz" -H pattern "$TMP" >/dev/null 2>&1
t "fz -H searches hidden files" h_adds_hidden

# CTRL-S sorts from a cache that only a finished search leaves behind
ctrl_s_sorts_the_cache() { [[ $(<"$TMP/args") == *ctrl-s:transform*sort* ]]; }
cache_needs_a_finished_search() { [[ $(<"$TMP/args") == *"tee "*rg.part*"&& mv"*rg.part*/rg* ]]; }
shim fzf 'printf "%s" "$*" >"$TMP/args"'
"$BIN/fz" pattern "$TMP" >/dev/null 2>&1
t "fz binds CTRL-S to sort the cached results" ctrl_s_sorts_the_cache
t "fz caches a search only once it has finished" cache_needs_a_finished_search

# running CTRL-S's transform and its reload sorts the matches and keeps rg's summary last
shim fzf 'printf "a:2\nb:1\n\n2 matches\n" >"$_FZ_TMP/rg"
for a; do case $a in ctrl-s:transform:*)
  r=$(bash -c "${a#ctrl-s:transform:}"); bash -c "${r#reload:}" >"$TMP/sorted" ;;
esac; done'
"$BIN/fz" pattern "$TMP" >/dev/null 2>&1
summary_stays_last() { [[ $(<"$TMP/sorted") == $'a:2\nb:1\n\n2 matches' ]]; }
t "fz CTRL-S sorts the matches and keeps the summary last" summary_stays_last

# the git file list is built on the first reload only
shim dotfiles '[ "$1" = ls-files ] && echo a.txt >>"$TMP/lsfiles"; exit 0'
shim rg 'exit 0'
shim fzf 'for a; do case $a in start:reload:*)
  bash -c "${a#start:reload:}"; wc -l <"$TMP/lsfiles" >"$TMP/first"
  bash -c "${a#start:reload:}"; wc -l <"$TMP/lsfiles" >"$TMP/second" ;;
esac; done'
"$BIN/fz" pattern >/dev/null 2>&1
file_list_built_once() { [[ $(<"$TMP/first") -gt 0 && $(<"$TMP/first") == "$(<"$TMP/second")" ]]; }
t "fz builds the git file list once per run" file_list_built_once

# a sorted list stays sorted after ENTER reloads it
shim dotfiles 'echo a.txt'
shim rg 'printf "b:1\na:2\n"'
shim fzf 'for a; do case $a in enter:*)
  r=${a#*+reload(}; touch "$_FZ_TMP/sorted"; bash -c "${r%)}" >"$TMP/entered" ;;
esac; done'
"$BIN/fz" pattern >/dev/null 2>&1
enter_keeps_the_sort() { [[ $(<"$TMP/entered") == $'a:2\nb:1' ]]; }
t "fz keeps a sorted list sorted after ENTER" enter_keeps_the_sort

# CTRL-O copies file:line, or just the file when there is no line
shim pbcopy 'cat >"$TMP/clip"'
shim fzf 'for a; do case $a in ctrl-o:execute-silent*)
  c=${a#ctrl-o:execute-silent(}; c=${c%)}; c=${c//\{1\}/f.txt}
  bash -c "${c//\{2\}/7}"; cp "$TMP/clip" "$TMP/with"
  bash -c "${c//\{2\}/}"; cp "$TMP/clip" "$TMP/without" ;;
esac; done'
"$BIN/fz" pattern >/dev/null 2>&1
copies_file_and_line() { [[ $(<"$TMP/with") == "f.txt:7" ]]; }
copies_file_alone() { [[ $(<"$TMP/without") == "f.txt" ]]; }
t "fz CTRL-O copies file:line" copies_file_and_line
t "fz CTRL-O copies just the file when there is no line" copies_file_alone

# several paths are all searched
shim fzf 'printf "%s" "$_FZ_FOLDERS_STR" >"$TMP/folders"'
mkdir -p "$TMP/a" "$TMP/b"
"$BIN/fz" pattern "$TMP/a" "$TMP/b" >/dev/null 2>&1
all_paths_are_searched() { [[ $(<"$TMP/folders") == "$TMP/a $TMP/b " ]]; }
t "fz searches every path given" all_paths_are_searched
exit $FAILED
