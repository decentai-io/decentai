#!/bin/sh
# One of DecentAI's main machines: a controller, a monitor, an api node and an edge, each started from its store. The
# stores are filled once the deployment is made (`decentai-deploy`, below): until then, Docker starts the nodes again
# and again. The recipe puts in each @NAME@.
set -eu

tries=0
until curl -fsSL https://decentai.io/install.sh -o /run/decentai-install.sh &&
      DECENTAI_VERSION='@VERSION@' sh /run/decentai-install.sh; do
  tries=$((tries + 1)); [ "$tries" -lt 10 ] || exit 1; sleep 30
done

# STORE begins the name of each store that the main machines read: one for each kind of node here, and one, filled by
# the recipe, with the databases and the bucket that it made. WORKERS is the workers' store. CONTROLLERS is where the
# workers reach the controllers: the inner load balancer.
cat > /etc/default/decentai-recipe <<'SETTINGS'
DOMAIN='@DOMAIN@'
EMAIL='@EMAIL@'
STORE='@STORE@'
WORKERS='@WORKERS@'
WORKER_KINDS='@KINDS@'
CONTROLLERS='@CONTROLLERS@'
SETTINGS

cat > /usr/local/sbin/decentai-deploy <<'SCRIPT'
#!/bin/sh
# Makes the deployment. It is run once, by the operator, on any one of the main machines: it asks for a passphrase, and
# hands them the private keys of the deployment's two roots. Then it fills the stores, from which every other machine
# starts by itself, and has this one's nodes start from them too, so that all the main machines are alike.
set -eu
. /etc/default/decentai-recipe

if docker cp decentai-controller:/controller/roots.pem - >/dev/null 2>&1; then
  echo "There is a deployment already, and this machine is one of its own." >&2
  exit 1
fi

decentai remove all --forget >/dev/null </dev/null  # the nodes here that wait for a deployment
if ! decentai install --domain "$DOMAIN" --email "$EMAIL" --kinds controller monitor api edge --from "$STORE-made"; then
  echo "The deployment isn't made. Put right what it says above, and run this again:" >&2
  echo "    sudo decentai remove all --forget && sudo decentai-deploy" >&2
  exit 1
fi

exec </dev/null  # nothing more is asked
echo
echo "The other machines are told of it."
# The nodes of a main machine ask the controller beside them: no machine reaches itself through the load balancer.
for kind in controller monitor api edge; do
  decentai fill "$STORE-$kind" --kinds "$kind" --controller decentai-controller:8004 --days 30
done
decentai fill "$WORKERS" --kinds $WORKER_KINDS --controller "$CONTROLLERS" --days 30
for kind in edge api monitor controller; do decentai remove "$kind"; done
for kind in controller monitor api edge; do decentai add "$kind" --from "$STORE-$kind"; done
echo
echo "Done. Each other machine joins within a few minutes."
SCRIPT

cat > /usr/local/sbin/decentai-join-keys <<'SCRIPT'
#!/bin/sh
# Puts new join keys into the stores, each week, so that a machine made later still joins. Any main machine may do it.
set -eu
. /etc/default/decentai-recipe
docker cp decentai-controller:/controller/roots.pem - >/dev/null 2>&1 || exit 0  # no deployment yet
for kind in monitor api edge; do
  decentai fill "$STORE-$kind" --kinds "$kind" --days 30 --join-keys-only
done
decentai fill "$WORKERS" --kinds $WORKER_KINDS --days 30 --join-keys-only
SCRIPT
chmod 755 /usr/local/sbin/decentai-deploy /usr/local/sbin/decentai-join-keys

cat > /etc/systemd/system/decentai-join-keys.service <<'UNIT'
[Unit]
Description=DecentAI: new join keys for the machines made later
After=docker.service
[Service]
Type=oneshot
WorkingDirectory=/root
ExecStart=/usr/local/sbin/decentai-join-keys
UNIT
cat > /etc/systemd/system/decentai-join-keys.timer <<'UNIT'
[Unit]
Description=DecentAI: new join keys, each week
[Timer]
OnCalendar=weekly
RandomizedDelaySec=1d
Persistent=true
[Install]
WantedBy=timers.target
UNIT
systemctl daemon-reload
systemctl enable --now decentai-join-keys.timer

cat > /etc/update-motd.d/99-decentai <<'MOTD'
#!/bin/sh
docker cp decentai-controller:/controller/roots.pem - >/dev/null 2>&1 && exit 0
printf '\nThis is one of the main machines of DecentAI, and the deployment is not made yet. Make it with:\n\n'
printf '    sudo decentai-deploy\n\n'
MOTD
chmod 755 /etc/update-motd.d/99-decentai

cd /root
for kind in controller monitor api edge; do
  decentai add "$kind" --from "@STORE@-$kind"
done
echo "DecentAI's main machine is ready."
