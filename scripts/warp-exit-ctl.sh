#!/bin/bash
# Entry != Exit routing for an AmneziaWG Docker container via Cloudflare WARP
# Includes healthcheck + automatic seamless failover to direct exit.
set -euo pipefail

CONTAINER_NAME="${CONTAINER_NAME:-awg-vpn}"
BRIDGE_IF="${BRIDGE_IF:-amn0}"
VPN_PORT="${VPN_PORT:-42102}"

ENV_FILE="/etc/wireguard/warp/warp-config.env"
KEY_FILE="/etc/wireguard/warp/warp.key"
STATE_FILE="/run/warp-exit.state"
TABLE_ID=51888
FWMARK=0x5750

source "$ENV_FILE"

bring_up_interface() {
  modprobe wireguard || true
  if ! ip link show warp0 >/dev/null 2>&1; then
    ip link add dev warp0 type wireguard
  fi
  ip link set mtu 1280 dev warp0
  wg set warp0 private-key /dev/stdin peer "$WARP_PEER_PUB" endpoint "$WARP_ENDPOINT" allowed-ips 0.0.0.0/0 persistent-keepalive 25 < "$KEY_FILE"
  ip -4 addr flush dev warp0
  ip -4 addr add "${WARP_V4}/32" dev warp0
  ip link set up dev warp0

  sysctl -qw net.ipv4.conf.all.rp_filter=2
  sysctl -qw net.ipv4.conf.default.rp_filter=2
  sysctl -qw net.ipv4.conf.warp0.rp_filter=2

  ip route replace default dev warp0 table "$TABLE_ID"
}

enable_routing() {
  bring_up_interface
  VPN_IP=$(docker inspect -f '{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}' "$CONTAINER_NAME")
  if [ -z "$VPN_IP" ]; then
    echo "ERROR: Could not determine container IP for $CONTAINER_NAME" >&2
    exit 1
  fi

  iptables -C DOCKER-USER -o warp0 -j ACCEPT 2>/dev/null || iptables -I DOCKER-USER 1 -o warp0 -j ACCEPT
  iptables -C DOCKER-USER -i warp0 -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT 2>/dev/null || iptables -I DOCKER-USER 1 -i warp0 -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT

  nft delete table ip vpn_warp_exit 2>/dev/null || true
  nft -f - <<NFT
table ip vpn_warp_exit {
  chain prerouting {
    type filter hook prerouting priority mangle; policy accept;
    ip daddr { 10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16, 127.0.0.0/8 } return
    iifname "$BRIDGE_IF" ip saddr $VPN_IP ct status != dnat udp sport != $VPN_PORT meta mark set $FWMARK
    iifname "$BRIDGE_IF" ip saddr $VPN_IP ct status != dnat meta l4proto != udp meta mark set $FWMARK
  }
  chain forward {
    type filter hook forward priority mangle; policy accept;
    oifname "warp0" tcp flags syn / syn,rst tcp option maxseg size set rt mtu
    iifname "warp0" tcp flags syn / syn,rst tcp option maxseg size set rt mtu
  }
  chain postrouting {
    type nat hook postrouting priority srcnat - 5; policy accept;
    oifname "warp0" masquerade
  }
}
NFT

  while ip rule del fwmark "$FWMARK" lookup "$TABLE_ID" priority 100 2>/dev/null; do :; done
  ip rule add fwmark "$FWMARK" lookup "$TABLE_ID" priority 100
  echo "warp_active:${VPN_IP}" > "$STATE_FILE"
}

disable_routing() {
  while ip rule del fwmark "$FWMARK" lookup "$TABLE_ID" priority 100 2>/dev/null; do :; done
  nft delete table ip vpn_warp_exit 2>/dev/null || true
  echo "direct_fallback" > "$STATE_FILE"
}

check_warp_health() {
  bring_up_interface
  curl -4 -fsS --max-time 4 --interface warp0 https://1.1.1.1/cdn-cgi/trace 2>/dev/null | grep -q "warp=on" && return 0
  sleep 1
  curl -4 -fsS --max-time 5 --interface warp0 https://1.1.1.1/cdn-cgi/trace 2>/dev/null | grep -q "warp=on"
}

watchdog() {
  if check_warp_health; then
    VPN_IP=$(docker inspect -f '{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}' "$CONTAINER_NAME" 2>/dev/null || true)
    WANT="warp_active:${VPN_IP}"
    CUR=$(cat "$STATE_FILE" 2>/dev/null || true)
    if [ "$CUR" != "$WANT" ] || ! ip rule show | grep -q "lookup $TABLE_ID"; then
      enable_routing
      logger -t warp-exit "WARP healthy: enabled exit routing ($WANT)"
    fi
  else
    if ip rule show | grep -q "lookup $TABLE_ID"; then
      disable_routing
      logger -t warp-exit "WARNING: WARP unreachable, switched to direct exit"
    fi
  fi
}

case "${1:-status}" in
  enable) enable_routing ;;
  disable) disable_routing ;;
  watchdog) watchdog ;;
  status)
    echo "state=$(cat "$STATE_FILE" 2>/dev/null || echo unknown)"
    wg show warp0 2>/dev/null | grep -E "^(interface:|  endpoint:|  latest handshake:|  transfer:)" || true
    curl -4 -fsS --max-time 4 --interface warp0 https://1.1.1.1/cdn-cgi/trace 2>/dev/null | grep -E "^(ip|warp|loc)=" || echo "warp_probe_failed"
    ;;
  *) echo "Usage: $0 {enable|disable|watchdog|status}" >&2; exit 1 ;;
esac
