#!/usr/bin/env python3
"""Show active AmneziaWG peers with human names, IPs, handshake age, and traffic."""
import json, subprocess, time, re

CONTAINER = "awg-vpn"
CONF_PATH = "/opt/amnezia/awg/awg0.conf"
TBL_PATH = "/opt/amnezia/awg/clientsTable"

tbl = json.load(open(TBL_PATH))
by_pub = {c["clientId"]: c.get("userData", {}) for c in tbl}
conf = open(CONF_PATH).read()
ip_by_pub = {}
for blk in re.split(r"\n(?=\[Peer\])", conf):
    mp = re.search(r"PublicKey\s*=\s*(\S+)", blk)
    mi = re.search(r"AllowedIPs\s*=\s*([0-9.]+)", blk)
    if mp and mi:
        ip_by_pub[mp.group(1)] = mi.group(1)

hs = subprocess.check_output(["docker", "exec", CONTAINER, "awg", "show", "awg0", "latest-handshakes"]).decode()
tr = subprocess.check_output(["docker", "exec", CONTAINER, "awg", "show", "awg0", "transfer"]).decode()
tr_map = {p[0]: (int(p[1]), int(p[2])) for line in tr.splitlines() if len(p := line.split()) >= 3}

now = int(time.time())
rows = []
for line in hs.splitlines():
    p = line.split()
    if len(p) >= 2 and int(p[1]) > 0:
        pub, ts = p[0], int(p[1])
        ud = by_pub.get(pub, {})
        name = ud.get("clientName", "Unnamed")
        owner = ud.get("owner", "")
        ip = ip_by_pub.get(pub, ud.get("ip", "?"))
        rx, tx = tr_map.get(pub, (0, 0))
        rows.append((now - ts, name, owner, ip, rx / 1048576, tx / 1048576))

rows.sort()
print(f"Total with handshake: {len(rows)} (online <5m: {sum(1 for r in rows if r[0] < 300)})")
for ago, name, owner, ip, rx, tx in rows:
    ow = f" ({owner})" if owner else ""
    t = f"{ago}s" if ago < 60 else (f"{ago // 60}m" if ago < 3600 else f"{ago // 3600}h")
    print(f"- {name}{ow} | {ip} | {t} ago | down {tx:.1f} MB / up {rx:.1f} MB")
