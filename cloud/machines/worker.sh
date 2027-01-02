#!/bin/sh
# A DecentAI worker: a node of each kind that it runs, started from the workers' store, which is filled once the
# deployment is made: until then, Docker starts each again and again. The recipe puts in each @NAME@.
set -eu

tries=0
until curl -fsSL https://decentai.io/install.sh -o /run/decentai-install.sh &&
      DECENTAI_VERSION='@VERSION@' sh /run/decentai-install.sh; do
  tries=$((tries + 1)); [ "$tries" -lt 10 ] || exit 1; sleep 30
done

cd /root
for kind in @KINDS@; do
  decentai add "$kind" --from "@WORKERS@"
done
echo "DecentAI's worker is ready."
