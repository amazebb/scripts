#!/usr/bin/env bash
# shellcheck disable=SC2329,SC2317,SC2016
source "$(dirname "$0")/lib.sh"

export LOG=$TMP/calls
export WIIM_AMP_PRO=amp WIIM_MINI_TURNTABLE=mini GROUP_TYPE=3 REPLY_TEXT=OK

# log each URL; answer slave lists with both devices as members
shim curl 'for a; do url=$a; done
echo "$url" >>"$LOG"
case $url in
*getSlaveList) echo "{\"group_type\": $GROUP_TYPE, \"ip\": \"amp\", \"x\": \"mini\"}" ;;
*getPlayerStatus) echo "{\"mode\": \"40\"}" ;;
*) echo "$REPLY_TEXT" ;;
esac'
shim sleep ':'

# commands sent, as "host command" lines, without the status polls
calls() { sed -e 's|https://||' -e 's|/httpapi.asp?command=| |' "$LOG" | grep -v getSlaveList; }

wiim_turntable_sequence() {
  : >"$LOG"
  "$BIN/wiim" turntable 2>/dev/null &&
    [[ $(calls) == "amp multiroom:Ungroup
mini setPlayerCmd:switchmode:line-in
amp ConnectMasterAp:JoinGroupMaster:ethmini:wifi0.0.0.0" ]]
}

# a join after the preset would turn home theater into a plain group
wiim_tv_sequence() {
  : >"$LOG"
  "$BIN/wiim" tv 2>/dev/null &&
    [[ $(calls) == "mini multiroom:Ungroup
amp MCUKeyShortClick:1" ]]
}

wiim_tv_needs_home_theater() {
  ! GROUP_TYPE=1 "$BIN/wiim" tv 2>/dev/null
}

wiim_stops_on_refusal() {
  : >"$LOG"
  ! REPLY_TEXT=Failed "$BIN/wiim" turntable 2>/dev/null && (($(wc -l <"$LOG") == 1))
}

wiim_options_override_env() {
  : >"$LOG"
  "$BIN/wiim" -p a2 -m m2 status >/dev/null && grep -q '//a2/' "$LOG" && grep -q '//m2/' "$LOG"
}

wiim_status_is_json_array() {
  "$BIN/wiim" status | jq -e 'length == 2 and .[0].ip == "amp" and
    .[1].player.mode == "40" and .[1].group.group_type == 3' >/dev/null
}

wiim_ssh_runs_allowed_action() {
  : >"$LOG"
  SSH_ORIGINAL_COMMAND=tv "$BIN/wiim-ssh" 2>/dev/null && grep -q MCUKeyShortClick "$LOG"
}

wiim_ssh_rejects_others() {
  local c
  : >"$LOG"
  for c in '' id 'tv; id' '-p evil status' 'tv status'; do
    SSH_ORIGINAL_COMMAND=$c "$BIN/wiim-ssh" >/dev/null 2>&1 && return 1
  done
  [[ ! -s $LOG ]]
}

t "wiim-ssh runs an allowed action" wiim_ssh_runs_allowed_action
t "wiim-ssh rejects anything else" wiim_ssh_rejects_others
if need "wiim status" jq; then
  t "wiim status prints one JSON object per device" wiim_status_is_json_array
fi
t "wiim turntable sends its commands in order" wiim_turntable_sequence
t "wiim tv plays the preset without joining" wiim_tv_sequence
t "wiim tv fails without home theater" wiim_tv_needs_home_theater
t "wiim stops at the first refused command" wiim_stops_on_refusal
t "wiim -p and -m override the environment" wiim_options_override_env
exit $FAILED
