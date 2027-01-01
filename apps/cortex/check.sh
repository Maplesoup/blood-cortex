#!/bin/sh
# Agents on three nodes, which here are three folders on one machine, with a pretended model. A node is killed in the middle of the work, each time another
# and at another moment. The agent has to finish all the same: what may be repeated is all done, and what must not be is done once at most. It leaves
# its folder in /tmp, to look into. With a folder as its argument it uses what has been built there.   sh apps/cortex/check.sh [FOLDER]
set -eu; OLD=${1:-}; cd "$(dirname "$0")/../.."; R=$PWD; D=$(mktemp -d /tmp/cortex.XXXXXX); echo "in $D"; P1=""; P2=""; P3=""; PM=""
trap 'kill -9 $P1 $P2 $P3 $PM 2>/dev/null || true' EXIT
if [ -n "$OLD" ]; then cp -r "$OLD/graft" "$OLD/cortex" "$OLD/releases" "$OLD/graft.pub" "$OLD/.graft" "$D/"; cd "$D"; else
  blood build graftctl.main --release --export-rt -o "$D/graft" > "$D/log" 2>&1 || { cat "$D/log"; exit 1; }
  blood build cortexapp.main --release -o "$D/cortex" > "$D/log" 2>&1 || { cat "$D/log"; exit 1; }
  cd "$D"; mkdir -p src/pkg; cp -r "$R/std" src/; for p in cortex helix bsqlite cells capsule walk git graft http tls html diff schedule verify; do cp -r "$R/pkg/$p" src/pkg/; done; mkdir src/apps; cp -r "$R/apps/cortex" "$R/apps/poke" src/apps/
  cd src; echo 'Workspace { members: ["std", "pkg/*", "pkg/tls/io", "pkg/git/config", "apps/*"] }' > workspace.blood
  "$D/graft" key > ../said; "$D/graft" group > ../said; "$D/graft" build apps/cortex > ../said 2>&1 || { cat ../said; exit 1; }
  # Another release: an agent that remembers one thing more, and a tool that says something else.
  sed -i 's/^    asked: u64 = 0, tries/    mood: u64 = 0\n&/' pkg/cortex/agent.blood; sed -i 's/about: "Reads a file, or/about: "Reads one file, or/' pkg/cortex/tools.blood
  if "$D/graft" build apps/cortex > ../said 2>&1; then echo "a step has to be written"; exit 1; fi
  sed -i 's/fill_in()/0/' apps/cortex/history/change.blood; "$D/graft" build apps/cortex > ../said 2>&1 || { cat ../said; exit 1; }
  cp -r releases graft.pub .graft ../; cd ..; fi
A="$D/graft"
bad() { echo "FAILED: $1"; for i in 1 2 3; do echo "node $i:"; tail -5 "$D/n$i/run.log"; done; show || true; exit 1; }
for i in 1 2 3; do mkdir -p n$i/.graft; cp graft.pub n$i/; cp .graft/group n$i/.graft/; done
node() { i=$1; shift; cd "$D/n$i"; "$A" run "$@" --at 127.0.0.1 > run.log 2>&1 & P=$!; cd "$D"; sleep 1.5; }
at() { n=$1; shift; (cd "$D/n$n" && timeout 200 "$A" "$@" > "$D/said" 2>&1) || { cat "$D/said"; bad "$*"; }; }
begin() { echo "$1"; W="$D/w$2"; mkdir -p "$W/app"; kill -9 $P1 $P2 $P3 $PM 2>/dev/null || true; sleep 0.3
  python3 -I "$R/apps/cortex/pretend.py" 8290 "$W/model.log" 2> "$W/model.err" & PM=$!
  for i in 1 2 3; do rm -f n$i/.graft/nodes n$i/.graft/last; printf a-key > n$i/key
    echo "{\"name\":\"m$i\",\"records\":\"$W/m$i.db\",\"copies\":3,\"folders\":[\"$W/app\"],\"key\":\"key\",\"url\":\"http://127.0.0.1:8290\"}" > n$i/cortex.json; done
  L="$D/releases/cortexapp-1.so"
  node 1 "$L" --port 8100; P1=$P; node 2 --port 8200 --join 127.0.0.1:8100; P2=$P; node 3 --port 8300 --join 127.0.0.1:8200; P3=$P; sleep 3
  (cd n1; "$D/cortex" say 7 "make a release") || bad say; }
on() { for i in 1 2 3; do if (cd "$D/n$i"; "$A" status > /dev/null 2>&1); then echo "$D/n$i"; return; fi; done; }
show() { (cd "$(on)"; "$D/cortex" show 7); }
lines() { cat "$W/app/$1" 2>/dev/null | wc -l; }
until_lines() { t=0; while [ "$(lines "$1")" -lt "$2" ]; do sleep 0.1; t=$((t+1)); [ $t -lt 600 ] || bad "$1 should have $2 lines"; done; }
finished() { t=0; while ! show | grep -q "^(at rest)" || ! show | grep -q "all is done"; do sleep 0.5; t=$((t+1)); [ $t -lt 240 ] || bad "it should have finished"; done
  s=$((t / 2)); (cd "$(on)"; timeout 60 "$D/cortex" wait 7) || bad "it should be at rest"; show > "$W/shown"
  [ "$(sort -u "$W/app/ran.txt" | wc -l)" = 36 ] || bad "all tests ran"; [ "$(lines ran.txt)" -le $((36 + $1)) ] || bad "$(lines ran.txt) runs of 36 tests"
  [ -z "$(sort "$W/app/published.txt" | uniq -d)" ] || bad "nothing is published twice"
  grep -q "of 36 succeeded" "$W/shown" || bad "a report"; grep -q "### t7" "$W/shown" || bad "t7 has failed"
  k=$(python3 -I -c 'import json,sys; print(max(l.count("interrupted: ") for l in open(sys.argv[1])))' "$W/model.log")
  [ $((24 - $(lines published.txt))) -le "$k" ] || bad "what is missing is said to have been interrupted"
  [ "$(cat "$W/app/notes/a.txt")" = "one
2" ] || bad "notes"; h=$(lines helped.txt); [ "$h" -le 2 ] || bad "$h helpers"
  echo "   ok: $s seconds more, $(lines ran.txt) runs of 36 tests, $(lines published.txt) of 24 published, $k interrupted, $(wc -l < "$W/model.log") requests"; }
begin "nobody dies" 0; finished 0; [ "$(lines published.txt)" = 24 ] || bad "all are published"; [ "$(lines helped.txt)" = 2 ] || bad "two helpers"
begin "node 1 dies while tests run" 1; until_lines ran.txt 6; kill -9 $P1; finished 4
begin "node 2 dies while tests run" 2; until_lines ran.txt 14; kill -9 $P2; finished 4
begin "node 3 dies while things are published" 3; until_lines published.txt 13; kill -9 $P3; finished 4
begin "a node dies and comes back, and then another dies" 4; until_lines ran.txt 6; kill -9 $P1; sleep 6; (cd n1; exec "$A" run > run.log 2>&1) & P1=$!; until_lines published.txt 9; sleep 3; kill -9 $P3; finished 4
begin "a new release while tests run, and back while things are published" 6; until_lines ran.txt 6; at 1 upgrade "$D/releases/cortexapp-2.so" --trial 1; until_lines published.txt 4; at 2 rollback; finished 24
grep -q "Reads one file, or" "$W/model.log" || bad "the new release was at work"
begin "all stop, and are started again" 5; until_lines ran.txt 6; kill -9 $P1 $P2 $P3; sleep 2; for i in 1 2 3; do rm -f n$i/.graft/nodes n$i/.graft/last; done
node 1 "$L" --port 8100; P1=$P; node 2 --port 8200 --join 127.0.0.1:8100; P2=$P; node 3 --port 8300 --join 127.0.0.1:8200; P3=$P; finished 36
echo "agents, on nodes: ok"
