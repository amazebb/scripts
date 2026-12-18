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
exit $FAILED
