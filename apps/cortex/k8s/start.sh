#!/bin/sh
# Starts a node that finds the others by itself. NODES: a name that stands for the addresses of all of them. POD_IP: that of this one, POD_NAME: what it is
# called, `..-0` for the one that begins if there is no other. RELEASE: the first release; whoever joins gets the one that the others run.
set -u; PORT=${PORT:-7900}
mkdir -p .graft releases
[ -e .graft/group ] || { cp "${SECRETS:-/secrets}/group" .graft/group; cp "${SECRETS:-/secrets}/graft.pub" graft.pub; }
while :; do
  for ip in $(getent ahostsv4 "$NODES" | awk '{ print $1 }' | sort -u); do
    [ "$ip" = "$POD_IP" ] && continue
    began=$(date +%s); graft run --at "$POD_IP" --port "$PORT" --join "$ip:$PORT" & P=$!; trap 'kill $P; wait $P; exit 0' TERM INT; wait $P; code=$?
    # It was a node for a while: whoever has started this starts it again, as another.
    [ $(($(date +%s) - began)) -lt 60 ] || exit $code
  done
  case $POD_NAME in *-0) exec graft run "$RELEASE" --at "$POD_IP" --port "$PORT" ;; esac
  sleep 2
done
