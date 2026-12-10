#!/usr/bin/env bash
# Run every tests/test_*.sh in parallel; exit non-zero if any fail

cd "$(dirname "$0")" || exit 1
out=$(mktemp -d) || exit 1
trap 'rm -rf "$out"' EXIT

files=(test_*.sh)
pids=()
for f in "${files[@]}"; do
  bash "$f" >"$out/$f" 2>&1 </dev/null &
  pids+=($!)
done

# print in file order, so the output of the files never interleaves
rc=0
for i in "${!files[@]}"; do
  wait "${pids[i]}" || rc=1
  cat "$out/${files[i]}"
done
exit $rc
