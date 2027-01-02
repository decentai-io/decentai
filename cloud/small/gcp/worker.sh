#!/bin/sh
# A DecentAI worker: the `decentai` command, and a node of each kind it runs. Each starts from the store, which the
# machine fills once the deployment is made there: until then, Docker starts it again and again. The recipe puts in
# each @NAME@.
set -eu

tries=0
until curl -fsSL https://decentai.io/install.sh -o /run/decentai-install.sh &&
      DECENTAI_VERSION='@VERSION@' sh /run/decentai-install.sh; do
  tries=$((tries + 1)); [ "$tries" -lt 10 ] || exit 1; sleep 30
done

cd /root
for kind in @KINDS@; do
  decentai add "$kind" --from @STORE@
done
