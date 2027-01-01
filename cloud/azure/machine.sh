#!/bin/sh
# DecentAI's machine: the `decentai` command, and a timer that fills the store for the workers once the deployment is
# made here. The deployment itself is made by `decentai install`, run by the operator, who is handed the roots'
# private keys. The recipe puts in each @NAME@.
set -eu

tries=0
until curl -fsSL https://decentai.io/install.sh -o /run/decentai-install.sh &&
      DECENTAI_VERSION='@VERSION@' sh /run/decentai-install.sh; do
  tries=$((tries + 1)); [ "$tries" -lt 10 ] || exit 1; sleep 30
done

mkdir -p /var/lib/decentai-share
cat > /etc/default/decentai-share <<'SETTINGS'
STORE=@STORE@
KINDS="@KINDS@"
SETTINGS
cat > /usr/local/sbin/decentai-share <<'SCRIPT'
#!/bin/sh
# Once a deployment is made on this machine, puts into the store what the workers start from: where the controller is,
# the roots, and for each kind that they run a join key and the variables of the one here. Again every 7 days, with
# join keys that last 30, so that a worker made later still joins.
set -eu
. /etc/default/decentai-share
docker inspect --format '{{.State.Running}}' decentai-controller 2>/dev/null | grep -qx true || exit 0
docker inspect decentai-edge >/dev/null 2>&1 || exit 0  # `decentai install` makes the edge last
[ -z "$(find shared -mmin -10080 2>/dev/null)" ] || exit 0
decentai fill "$STORE" --kinds $KINDS --days 30
touch shared
SCRIPT
chmod 755 /usr/local/sbin/decentai-share
cat > /etc/systemd/system/decentai-share.service <<'UNIT'
[Unit]
Description=DecentAI: what the workers start from, put into the store
After=docker.service
[Service]
Type=oneshot
WorkingDirectory=/var/lib/decentai-share
ExecStart=/usr/local/sbin/decentai-share
UNIT
cat > /etc/systemd/system/decentai-share.timer <<'UNIT'
[Unit]
Description=DecentAI: the store kept filled for the workers
[Timer]
OnBootSec=2min
OnUnitActiveSec=5min
[Install]
WantedBy=timers.target
UNIT
systemctl daemon-reload
systemctl enable --now decentai-share.timer

cat > /etc/update-motd.d/99-decentai <<'MOTD'
#!/bin/sh
docker inspect decentai-controller >/dev/null 2>&1 && exit 0
printf '\nDecentAI is on this machine, and the deployment is not made yet. Make it with:\n\n'
printf '    cd ~ && sudo decentai install --domain @DOMAIN@ --email @EMAIL@\n\n'
MOTD
chmod 755 /etc/update-motd.d/99-decentai
echo "DecentAI's machine is ready."
