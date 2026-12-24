# AmneziaWG + Domain Failover + Dual-IP Exit + Autonomous AI VPN Admin (n8n)

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![Docker](https://img.shields.io/badge/Docker-Ready-2496ED.svg)](docker-compose.yml)
[![n8n](https://img.shields.io/badge/n8n-Self--Hosted%20AI%20Agent-FF6D5A.svg)](n8n/)
[![BBR](https://img.shields.io/badge/TCP-BBR%20%2B%20fq-brightgreen.svg)](scripts/sysctl-speed.conf)

> A battle-tested, self-hosted VPN stack designed to survive aggressive DPI/throttling — paired with a **god-tier autonomous AI VPN Administrator in Telegram** (self-hosted free `n8n` + GPT + Whisper Voice + Vision Photo/QR + direct SSH + DNS failover).

*(Русская версия гайда: [README.ru.md](README.ru.md))*

---

## What Makes This Stack Different

### Part 1 — Unkillable VPN Infrastructure (3-Layer Defense)
```mermaid
flowchart LR
    C["Client (Wi-Fi / 4G / LTE)"] -->|"AmneziaWG UDP\nvpn.example.com:42102\n(polymorphic handshake)"| E["VPS (Entry IP)"]
    E -->|"nftables fwmark\n+ table 51888"| W["warp0 (Cloudflare WARP)"]
    W -->|"Exit IP ≠ Entry IP"| I["Internet"]
```
1. **Domain-First Routing (`vpn.example.com`):** Client configs never hardcode a VPS IP. Migrating to a new server or country takes **one DNS A-record flip** — zero key re-issuance.
2. **Polymorphic Handshakes (AmneziaWG):** Randomized junk packets (`Jc`, `Jmin`, `Jmax`), header offsets (`S1..S4`), and custom header ranges (`H1..H4`) eliminate standard WireGuard DPI fingerprints — and can be rotated when moving servers.
3. **Dual-IP Separation (`Entry ≠ Exit` + 15s Auto-Watchdog):** Inbound traffic hits your VPS entry IP, outbound traffic exits through a separate Cloudflare WARP tunnel (`warp0`) with an automatic failover watchdog ([`scripts/warp-exit-ctl.sh`](scripts/warp-exit-ctl.sh)).
4. **Max Speed on Mobile & Wi-Fi:** Linux `TCP BBR + fq` + 16 MB buffers ([`scripts/sysctl-speed.conf`](scripts/sysctl-speed.conf)) and `MTU = 1280` matching `warp0` to eliminate LTE/4G fragmentation.

### Part 2 — Autonomous AI VPN Administrator in Telegram (Free Self-Hosted `n8n`)
Instead of SSH-ing from a laptop at 2 AM, you manage your entire VPN fleet from **one private Telegram chat** (locked strictly to your `chat_id`):

```mermaid
flowchart LR
    TG["Owner Telegram\n(Text / Voice / Photo & QR)"] --> N8N["Self-Hosted n8n (Free)"]
    N8N -->|"Voice"| WH["Whisper (Speech-to-Text)"]
    N8N -->|"Photo / Screenshot / QR"| VI["Vision (Image Analysis)"]
    WH --> AG["AI DevOps Agent (GPT)"]
    VI --> AG
    N8N -->|"Text"| AG
    AG -->|"SSH Tool"| VPS["Main & Reserve VPS\n(VPN + WARP + DNS + Web)"]
```

- **Understands everything:** plain **Text**, **Voice messages** (Whisper), and **Screenshots / Photos / QR codes** (Vision) with shared conversation memory.
- **Real execution, not just advice:** checks live handshakes and traffic with client names ([`scripts/vpn-online.py`](scripts/vpn-online.py)), monitors 2-IP WARP health, detects silent DPI/TSPU throttling, issues new `.conf` + QR + `vpn://` links directly into Telegram, manages DNS failover, and even reads fresh GitHub repos/docs ([`scripts/web-fetch.py`](scripts/web-fetch.py)).
- **Human-in-the-loop safety:** read-only checks run instantly; any destructive change, key deletion, or server migration presents a short plan first, asks for your **"Yes"**, takes a dated backup, applies changes softly (zero dropped sessions), and verifies the result.
- **$0/month for n8n:** runs in its own isolated Docker container on your VPS (you only pay pennies for your own OpenAI API usage).

---

## Repository Layout

| Path | Purpose |
|---|---|
| [`docker-compose.yml`](docker-compose.yml) | Isolated AmneziaWG container (`amn0`) |
| [`scripts/warp-exit-ctl.sh`](scripts/warp-exit-ctl.sh) | Dual-IP `nftables` + policy routing (`fwmark`) + 15s auto-watchdog |
| [`scripts/sysctl-speed.conf`](scripts/sysctl-speed.conf) | Kernel `BBR + fq` + 16 MB UDP/TCP buffer tuning |
| [`scripts/vpn-online.py`](scripts/vpn-online.py) | Instant online peer report (names, owners, IPs, handshakes, traffic) |
| [`scripts/web-fetch.py`](scripts/web-fetch.py) | Clean CLI reader for GitHub repos, releases, READMEs & web docs |
| [`n8n/vpn-admin-agent-workflow.json`](n8n/vpn-admin-agent-workflow.json) | Sanitized n8n workflow: Telegram (Text + Voice + Photo/QR) → AI Agent |
| [`n8n/ssh-subworkflow.json`](n8n/ssh-subworkflow.json) | Sanitized n8n SSH router sub-workflow (strict `Switch`, zero misrouting) |
| [`templates/client.conf.example`](templates/client.conf.example) | Sanitized client config template (domain endpoint + MTU 1280) |

---

## Quick Start

### 1. Deploy VPN + Dual-IP WARP
```bash
apt-get update && apt-get install -y docker.io docker-compose-v2 wireguard-tools nftables curl jq
cp scripts/sysctl-speed.conf /etc/sysctl.d/99-vpn-speed.conf && sysctl --system
docker compose up -d
install -m 700 scripts/warp-exit-ctl.sh /usr/local/sbin/warp-exit-ctl
install -m 700 scripts/vpn-online.py /usr/local/sbin/vpn-online
install -m 700 scripts/web-fetch.py /usr/local/sbin/web-fetch
```
Verify dual-IP exit (`warp=on`):
```bash
docker exec awg-vpn curl -4 -sS https://1.1.1.1/cdn-cgi/trace | grep -E "^(ip|warp|loc)="
```

### 2. Deploy the Free Self-Hosted AI VPN Admin (`n8n`)
1. Run `n8n` behind Caddy/Nginx HTTPS on `n8n.example.com`.
2. Import [`n8n/ssh-subworkflow.json`](n8n/ssh-subworkflow.json) and [`n8n/vpn-admin-agent-workflow.json`](n8n/vpn-admin-agent-workflow.json).
3. Plug in **your own** credentials in n8n:
   - Telegram Bot Token (from `@BotFather`) + replace `YOUR_TELEGRAM_CHAT_ID` in the `Owner Only` node.
   - OpenAI API Key.
   - SSH Private Key credential(s) for your VPS.
4. Activate both workflows and message your bot in Telegram — by text, voice, or screenshot.

---

## Disclaimer & Star ⭐

This repository contains **only generic templates, routing scripts, and sanitized n8n JSON workflows** — zero private keys, domains, IPs, or personal data.

If this VPN + AI Admin setup saved you hours of manual work, leave a ⭐ **Star**!  
Questions or ideas? Open an **Issue** or **Discussion** — happy to help.
