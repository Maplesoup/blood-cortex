#!/bin/sh
# What runs on another machine than the one that the files are on: node 1 alone has the project, 2 and 3 run commands for it. Each keeps its sandboxes for
# itself. `claude.py` stands in for whatever works in the sandbox. As for `check_claude.sh`:   sh apps/cortex/check_elsewhere.sh [FOLDER]
set -eu; OLD=${1:-}; cd "$(dirname "$0")/../.."; R=$PWD; D=$(mktemp -d /tmp/elsewhere.XXXXXX); echo "in $D"; P1=""; P2=""; P3=""
trap 'kill -9 $P1 $P2 $P3 2>/dev/null || true' EXIT
if [ -n "$OLD" ]; then cp -r "$OLD/bin" "$OLD/graft" "$OLD/cortex" "$OLD/releases" "$OLD/graft.pub" "$OLD/.graft" "$D/"; cd "$D"; else
  blood build graftctl.main --release --export-rt -o "$D/graft" > "$D/log" 2>&1 || { cat "$D/log"; exit 1; }
  blood build cortexapp.main --release -o "$D/cortex" > "$D/log" 2>&1 || { cat "$D/log"; exit 1; }
  mkdir "$D/bin"; blood build capsuleapp.main --release -o "$D/bin/capsule" > "$D/log" 2>&1 || { cat "$D/log"; exit 1; }
  cd "$D"; mkdir -p src/pkg src/apps; cp -r "$R/std" src/; for p in cortex helix bsqlite cells capsule walk git graft http tls html diff schedule verify; do cp -r "$R/pkg/$p" src/pkg/; done; cp -r "$R/apps/cortex" "$R/apps/poke" src/apps/
  cd src; echo 'Workspace { members: ["std", "pkg/*", "pkg/tls/io", "pkg/git/config", "apps/*"] }' > workspace.blood
  "$D/graft" key > ../said; "$D/graft" group > ../said; "$D/graft" build apps/cortex > ../said 2>&1 || { cat ../said; exit 1; }
  cp -r releases graft.pub .graft ../; cd ..; fi
cp "$D/cortex" "$D/bin/"; PATH="$D/bin:$PATH"; export PATH; A="$D/graft"; L="$D/releases/cortexapp-1.so"; W="$D/w"; P="$W/app"
bad() { echo "FAILED: $1"; for i in 1 2 3; do echo "node $i:"; tail -5 "$D/n$i/run.log"; done; cat "$W/fake/log" || true; show 7 || true; for f in "$P"/*.txt; do echo "$f: $(tail -c 600 "$f")"; done; exit 1; }
for i in 1 2 3; do mkdir -p n$i/.graft; cp graft.pub n$i/; cp .graft/group n$i/.graft/; done
node() { i=$1; shift; cd "$D/n$i"; CAPSULE_HOME="$W/store$i" FAKE="$W/fake" "$A" run "$@" --at 127.0.0.1 > run.log 2>&1 & Q=$!; cd "$D"; sleep 1.5; }
show() { (cd "$D/n1"; "$D/cortex" show "$1"); }
say() { (cd n1; "$D/cortex" say "$1" "$2") || bad say; }
rested() { (cd n1; timeout ${2:-60} "$D/cortex" wait "$1") || bad "agent $1 should be at rest"; show "$1" > "$W/shown$1"; ! grep -q "did not finish\|not applied" "$W/shown$1" || { cat "$W/shown$1"; bad "agent $1 should have finished"; }; }
mkdir -p "$P/many" "$P/empty" "$P/.git" "$W/fake/t1"; echo code > "$P/code"; echo secret > "$P/.git/config"; printf '#!/bin/sh\necho runs\n' > "$P/run.sh"; chmod 755 "$P/run.sh"; echo x > "$P/locked"; chmod 444 "$P/locked"; ln -s code "$P/link"; : > "$P/nothing"
head -c 30000000 /dev/urandom > "$P/big"; python3 -c "
for i in range(3000): open('$P/many/%d' % i, 'w').write('file %d ' % i * 200)"; echo ignored/ > "$P/.gitignore"; mkdir "$P/ignored"; echo i > "$P/ignored/i"
printf t1 > n1/token; echo "{\"name\":\"m1\",\"records\":\"$W/m1.db\",\"copies\":3,\"folders\":[\"$P\"],\"model\":\"claude-code\",\"check\":\"elsewhere './run.sh && ! grep bug code'\",\"claude\":{\"program\":\"$R/apps/cortex/claude.py\",\"token\":\"$D/n1/token\",\"at_once\":2,\"may\":{\"write\":[\"$W/fake\"],\"env\":[\"FAKE=$W/fake\"]}}}" > n1/cortex.json
for i in 2 3; do echo "{\"name\":\"m$i\",\"records\":\"$W/m$i.db\",\"copies\":3,\"folders\":[],\"also\":[\"tag$i\"],\"elsewhere\":{\"at_once\":2,\"may\":{\"env\":[\"MACHINE=m$i\"]}}}" > n$i/cortex.json; done
node 1 "$L" --port 8400; P1=$Q; node 2 --port 8500 --join 127.0.0.1:8400; P2=$Q; node 3 --port 8600 --join 127.0.0.1:8500; P3=$Q; sleep 3
cat > "$W/fake/list.sh" <<'X'
find . -mindepth 1 ! -name '*.txt' ! -path './.git*' -printf '%P %y %m %l\n' | sort; find . -type f ! -name '*.txt' ! -path './.git/*' -printf '%P %T@\n' | sort; find . -type f ! -name '*.txt' ! -path './.git/*' -print0 | sort -z | xargs -0 sha256sum
X
cp "$W/fake/list.sh" "$P/"
echo "the same files, whatever was done to them"
say 7 "do: echo more >> code; rm many/7; mv many/8 many/eight; chmod 600 many/9; echo new > new; mkdir a; ln -s ../code a/l; echo i >> ignored/i; touch -d 2001-01-01 many/10
do: sh list.sh > /tmp/here; date +%s%N > /tmp/1; elsewhere 'sh list.sh | sha256sum' > /tmp/there; date +%s%N > /tmp/2; elsewhere 'sh list.sh | sha256sum' >> /tmp/there; date +%s%N > /tmp/3; sha256sum < /tmp/here > mine.txt; cat /tmp/there > there.txt
do: echo \$(( (\$(cat /tmp/2) - \$(cat /tmp/1)) / 1000000 )) \$(( (\$(cat /tmp/3) - \$(cat /tmp/2)) / 1000000 )) > took.txt
do: elsewhere 'ls -a .git 2>&1; ls $W/app/../m1.db 2>&1; echo \$MACHINE' > secret.txt; elsewhere 'exit 3' > three.txt; echo \$? >> three.txt"
rested 7; [ "$(sort -u "$P/there.txt")" = "$(cat "$P/mine.txt")" ] && [ "$(wc -l < "$P/there.txt")" = 2 ] || bad "it should be the same there"; echo "   ms, the first time and the second: $(cat "$P/took.txt")"
! grep -q "config" "$P/secret.txt" && grep -q "^m[23]" "$P/secret.txt" || bad "nothing but the files should be there"; [ "$(tail -1 "$P/three.txt")" = 1 ] && grep -q "Exit code: 3" "$P/three.txt" || bad "how it ended should be known"
grep -q "knows of others" "$W/fake/log" || bad "it should have been told"
echo "the check runs there, and what does not pass comes back"; say 8 "do: echo bug >> code
fix: sed -i s/bug/good/ code"; rested 8; [ "$(tail -1 "$P/code")" = good ] || bad "it should have been corrected"
echo "many at once, and one that is asked for by name"; say 9 "do: elsewhere --each 'a b c d' 'sleep 1; echo \$MACHINE {item}; [ {item} != c ]' > each.txt; elsewhere --on tag3 'echo \$MACHINE' > on.txt; elsewhere echo 'two  words' > words.txt"
rested 9; grep -q "3 of 4" "$P/each.txt" && grep -q "### c" "$P/each.txt" && [ "$(cat "$P/on.txt")" = m3 ] && [ "$(cat "$P/words.txt")" = "two  words" ] || bad "3 of 4, and m3"
echo "what is made there comes back"; say 10 "do: elsewhere --bring made --bring code --bring none 'mkdir -p made/x; head -c 5000000 big > made/x/part; chmod 700 made/x/part; ln -s part made/x/l; echo built >> code; echo junk > junk; sleep 0.2' > bring.txt"
rested 10; [ "$(sha256sum < "$P/made/x/part")" = "$(head -c 5000000 "$P/big" | sha256sum)" ] && [ "$(stat -c %a "$P/made/x/part")" = 700 ] && [ "$(readlink "$P/made/x/l")" = part ] && [ "$(tail -1 "$P/code")" = built ] && [ ! -e "$P/junk" ] && grep -q 'nothing at `none`' "$P/bring.txt" || bad "it should have come back"
echo "a machine dies while it is at it"; say 11 "do: elsewhere 'echo \$MACHINE; sleep 6; echo end' > dies.txt"; t=0; until K=$(pgrep -f 'sleep 6; echo end' | head -1) && [ -n "$K" ] && ls "$W"/store[23]/boxes 2>/dev/null | grep -q away; do sleep 0.2; t=$((t+1)); [ $t -lt 150 ] || bad "it should begin"; done; sleep 0.5
if ls "$W/store2/boxes" | grep -q away; then X=2; else X=3; fi; eval kill -9 \$P$X; rested 11 90; grep -q end "$P/dies.txt" && ! grep -q "^m$X" "$P/dies.txt" || bad "the other should have done it"; echo "   m$X died, and $(head -1 "$P/dies.txt") did it"
echo "nobody has it"; say 12 "do: elsewhere --on gpu true > gpu.txt; true"; rested 12 100; grep -q "no machine offers all of: elsewhere, gpu" "$P/gpu.txt" || bad "it should say so"
for i in 1 2 3; do [ $i = $X ] || [ "$(CAPSULE_HOME="$W/store$i" capsule list | wc -l)" = 0 ] || bad "no sandbox should be left on m$i"; done
echo "commands elsewhere: ok"
