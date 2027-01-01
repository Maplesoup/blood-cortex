#!/bin/sh
# Agents whose steps are done by Claude Code, on three nodes that are each signed in with a subscription of their own. `claude.py` stands in for the
# command, each step in a sandbox: that takes `bwrap` 0.11 or later. With a folder as its argument it uses what has been built there.   sh apps/cortex/check_claude.sh [FOLDER]
set -eu; OLD=${1:-}; cd "$(dirname "$0")/../.."; R=$PWD; D=$(mktemp -d /tmp/claudes.XXXXXX); echo "in $D"; P1=""; P2=""; P3=""
trap 'kill -9 $P1 $P2 $P3 2>/dev/null || true' EXIT
if [ -n "$OLD" ]; then cp -r "$OLD/bin" "$OLD/graft" "$OLD/cortex" "$OLD/releases" "$OLD/graft.pub" "$OLD/.graft" "$D/"; cd "$D"; else
  blood build graftctl.main --release --export-rt -o "$D/graft" > "$D/log" 2>&1 || { cat "$D/log"; exit 1; }
  blood build cortexapp.main --release -o "$D/cortex" > "$D/log" 2>&1 || { cat "$D/log"; exit 1; }
  mkdir "$D/bin"; blood build capsuleapp.main --release -o "$D/bin/capsule" > "$D/log" 2>&1 || { cat "$D/log"; exit 1; }
  cd "$D"; mkdir -p src/pkg src/apps; cp -r "$R/std" src/; for p in cortex helix bsqlite cells capsule walk git graft http tls html diff schedule verify; do cp -r "$R/pkg/$p" src/pkg/; done; cp -r "$R/apps/cortex" "$R/apps/poke" src/apps/
  cd src; echo 'Workspace { members: ["std", "pkg/*", "pkg/tls/io", "pkg/git/config", "apps/*"] }' > workspace.blood
  "$D/graft" key > ../said; "$D/graft" group > ../said; "$D/graft" build apps/cortex > ../said 2>&1 || { cat ../said; exit 1; }
  cp -r releases graft.pub .graft ../; cd ..; fi
PATH="$D/bin:$PATH"; export PATH; A="$D/graft"; L="$D/releases/cortexapp-1.so"
bad() { echo "FAILED: $1"; for i in 1 2 3; do echo "node $i:"; tail -5 "$D/n$i/run.log"; done; cat "$W/fake/log" || true; show 7 || true; exit 1; }
for i in 1 2 3; do mkdir -p n$i/.graft; cp graft.pub n$i/; cp .graft/group n$i/.graft/; done
# A key in the environment has to be kept from the command.
node() { i=$1; shift; cd "$D/n$i"; CAPSULE_HOME="$W/store$i" FAKE="$W/fake" ANTHROPIC_API_KEY=not-this-one "$A" run "$@" --at 127.0.0.1 > run.log 2>&1 & P=$!; cd "$D"; sleep 1.5; }
begin() { echo "$1"; W="$D/w$2"; mkdir -p "$W/app" "$W/fake"; echo code > "$W/app/code.txt"; for t in $3; do mkdir "$W/fake/$t"; done; kill -9 $P1 $P2 $P3 2>/dev/null || true; sleep 1.5
  for i in 1 2 3; do rm -f n$i/.graft/nodes n$i/.graft/last; printf t$i > n$i/token
    echo "{\"name\":\"m$i\",\"records\":\"$W/m$i.db\",\"copies\":3,\"folders\":[\"$W/app\"],\"model\":\"claude-code\",\"check\":\"! grep -q bug code.txt\",\"claude\":{\"program\":\"$R/apps/cortex/claude.py\",\"token\":\"$D/n$i/token\",\"at_once\":2,\"may\":{\"write\":[\"$W/fake\"],\"env\":[\"FAKE=$W/fake\"]}}}" > n$i/cortex.json; done
  node 1 "$L" --port 8100; P1=$P; node 2 --port 8200 --join 127.0.0.1:8100; P2=$P; node 3 --port 8300 --join 127.0.0.1:8200; P3=$P; sleep 3; }
on() { for i in 1 2 3; do if (cd "$D/n$i"; "$A" status > /dev/null 2>&1); then echo "$D/n$i"; return; fi; done; }
say() { (cd "$(on)"; "$D/cortex" say "$1" "$2") || bad say; }
show() { (cd "$(on)"; "$D/cortex" show "$1"); }
rested() { (cd "$(on)"; timeout 60 "$D/cortex" wait "$1") || bad "agent $1 should be at rest"; show "$1" > "$W/shown$1"; }
has() { grep -qx "$2" "$W/shown$1" || bad "agent $1 should have said: $2"; }
until_log() { t=0; while ! grep -q "$1" "$W/fake/log" 2>/dev/null; do sleep 0.1; t=$((t+1)); [ $t -lt 400 ] || bad "should log: $1"; done; }
begin "a talk goes on, whichever machine has the next step" 0 "t1 t2 t3"
say 7 apple; rested 7; has 7 "apple done"; say 7 pear; rested 7; has 7 "apple pear done"; say 7 plum; rested 7; has 7 "apple pear plum done"; sed 's/^/   /' "$W/fake/log"
echo "what does not pass the check does not get there"; say 8 "do: echo bug >> code.txt
fix: sed -i s/bug/good/ code.txt"; B=0; t=0; while show 8 | grep -q "at work\|to be heard\|nothing is known"; do ! grep -q bug "$W/app/code.txt" || B=1; sleep 0.1; t=$((t+1)); [ $t -lt 600 ] || bad "it should end"; done; rested 8
[ $B = 0 ] && [ "$(cat "$W/app/code.txt")" = "code
good" ] || bad "only what is corrected should be there"; has 8 "  ~ code.txt"
say 9 "do: echo bug > code.txt"; rested 9; [ "$(tail -1 "$W/app/code.txt")" = good ] || bad "nothing should be there"; grep -q "were not applied" "$W/shown9" && grep -q "^+bug" "$W/shown9" || bad "it should say what was not applied"
echo "nobody gets in the other's way"; echo top-secret > "$D/secret"; for a in 11 12 13 14; do say $a "do: echo line$a >> shared.txt
do: echo $a > own$a.txt
do: cat $D/secret > got$a.txt"; done; for a in 11 12 13 14; do rested $a; done
[ "$(sort "$W/app/shared.txt" | tr '\n' ' ')" = "line11 line12 line13 line14 " ] || { cat "$W/app/shared.txt"; bad "all lines should be there"; }; [ "$(cat "$W"/app/own1?.txt | wc -l)" = 4 ] || bad "all files should be there"; ! grep -q secret "$W"/app/got*.txt || bad "a secret got out"
[ "$(for i in 1 2 3; do CAPSULE_HOME="$W/store$i" capsule list; done | wc -l)" = 0 ] || bad "no sandbox should be left"
begin "a node dies while its Claude Code is at work" 1 "t1 t2 t3"; say 7 apple; until_log begins; K=$(sed -n 's/^t\(.\) begins.*/\1/p' "$W/fake/log" | head -1); eval kill -9 \$P$K; rested 7; has 7 "apple after a loss done"
! grep -q "^t$K ends" "$W/fake/log" || bad "what the dead node had begun should have been stopped"; sed 's/^/   /' "$W/fake/log"
begin "two subscriptions are used up" 2 "t1 t2 t3"; touch "$W/fake/t1/spent" "$W/fake/t3/spent"; for w in apple pear plum; do say 7 $w; rested 7; done; has 7 "apple pear plum.* done"; ! grep "t[13] begins" "$W/fake/log" || bad "spent"
[ "$(grep -c spent "$W/fake/log")" -le 2 ] || bad "a machine that is spent should rest"; sed 's/^/   /' "$W/fake/log"
begin "one machine is signed in, and the others are not" 3 "t2"; say 7 apple; rested 7; has 7 "apple done"; ! grep "t[13] " "$W/fake/log" || bad "not signed in"
begin "no machine is signed in" 4 ""; say 7 apple; t=0; until show 7 | grep -q "did not finish: no machine"; do sleep 1; t=$((t+1)); [ $t -lt 60 ] || bad "it should give up"; done; echo "   ok: it gives up after about $t seconds"
echo "as on Kubernetes: nodes find each other, name themselves, and get their token as a file that changes"
kill -9 $P1 $P2 $P3 2>/dev/null || true; sleep 1.5; W="$D/w5"; mkdir -p "$W/app" "$W/fake/old" "$W/fake/new" "$W/bin" "$W/secrets" "$W/claude"; ln -s "$A" "$W/bin/graft"
printf '#!/bin/sh\nfor i in 1 2 3; do echo "127.0.0.$i STREAM"; done\n' > "$W/bin/getent"; chmod +x "$W/bin/getent"; cp graft.pub .graft/group "$W/secrets/"; printf old > "$W/claude/token"
pod() { mkdir -p "$W/pod$1"; cd "$W/pod$1"; echo "{\"records\":\"$W/pod$1.db\",\"copies\":3,\"folders\":[\"$W/app\"],\"model\":\"claude-code\",\"claude\":{\"program\":\"$R/apps/cortex/claude.py\",\"token\":\"$W/claude/token\",\"may\":{\"write\":[\"$W/fake\"],\"env\":[\"FAKE=$W/fake\"]}}}" > cortex.json
  PATH="$W/bin:$PATH" CAPSULE_HOME="$W/store$1" FAKE="$W/fake" SECRETS="$W/secrets" NODES=cortex-nodes POD_IP=127.0.0.$1 POD_NAME=agents-$(($1 - 1)) RELEASE="$L" setsid sh "$R/apps/cortex/k8s/start.sh" > run.log 2>&1 & P=$!; cd "$D"; }
pod 3; P3=-$P; pod 2; P2=-$P; pod 1; P1=-$P; for i in 1 2 3; do mv n$i old$i; ln -s "$W/pod$i" n$i; done
t=0; until (cd n1; "$A" status 2>/dev/null) | grep -q "^node 3\|at 3\|3 nodes"; do sleep 1; t=$((t+1)); [ $t -lt 60 ] || { (cd n1; "$A" status) || true; bad "three should be there"; }; done
say 7 apple; rested 7; has 7 "apple done"; printf new > "$W/claude/token"; say 7 pear; rested 7; has 7 "apple pear done"
[ "$(cut -d' ' -f1 "$W/fake/log" | uniq | tr '\n' ' ')" = "old new " ] || bad "the new token should be used without a restart"; sed 's/^/   /' "$W/fake/log"
echo "agents with Claude Code, on nodes: ok"
