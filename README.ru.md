# AmneziaWG + Домен + Двойной IP (Entry ≠ Exit) + Автономный ИИ VPN-админ в Telegram

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![Docker](https://img.shields.io/badge/Docker-Ready-2496ED.svg)](docker-compose.yml)
[![n8n](https://img.shields.io/badge/n8n-AI%20VPN%20Agent-FF6D5A.svg)](n8n/)

> Обезличенный шаблон отказоустойчивой self-hosted VPN-архитектуры для работы в условиях жёсткого DPI/ТСПУ (Wi-Fi и мобильные операторы) + **божественный автономный ИИ-администратор в Telegram** на бесплатном self-hosted `n8n` (понимает текст, голосовые, скриншоты/QR, ходит по SSH, следит за серверами, выдаёт ключи и переносит инфраструктуру).

*(English version: [README.md](README.md))*

---

## 1. VPN-инфраструктура, которую не берут блокировки (3 слоя)

```mermaid
flowchart LR
    C["Клиент (Wi-Fi / 4G / LTE)"] -->|"AmneziaWG UDP\nvpn.example.com:42102\n(изменяемое рукопожатие)"| E["VPS (Entry IP)"]
    E -->|"nftables fwmark\n+ таблица 51888"| W["warp0 (Cloudflare WARP)"]
    W -->|"Exit IP ≠ Entry IP"| I["Интернет"]
```

1. **Домен вместо IP (`vpn.example.com`):** в ключах нет жёсткого IP. Переезд на новый сервер занимает 2 минуты и 1 правку A-записи в DNS — ключи перевыдавать не нужно.
2. **Разные сигналы рукопожатия (AmneziaWG):** мусорные пакеты (`Jc`, `Jmin`, `Jmax`) и кастомные заголовки (`S1..S4`, `H1..H4`) убирают сигнатуру WireGuard от DPI и могут меняться при смене сервера.
3. **Технология 2 IP (`Entry ≠ Exit` + Watchdog 15 сек):** вход идёт на ваш VPS, выход — через Cloudflare WARP (`warp0`) с другим IP и авто-откатом при сбое ([`scripts/warp-exit-ctl.sh`](scripts/warp-exit-ctl.sh)).
4. **Скорость на максимум:** `TCP BBR + fq` + 16 MB буферы ([`scripts/sysctl-speed.conf`](scripts/sysctl-speed.conf)) и `MTU = 1280` без фрагментации на мобильной связи.

---

## 2. Автономный ИИ VPN-администратор в Telegram (бесплатный `n8n`)

Вся инфраструктура управляется из одного закрытого чата в Telegram (жёсткий фильтр только по вашему `chat_id`):
- **Понимает текст, голосовые сообщения (Whisper RU) и скриншоты/фото/QR-коды (Vision)** с общей памятью диалога.
- **Реально делает, а не просто советует:** через SSH проверяет онлайн с именами и трафиком ([`scripts/vpn-online.py`](scripts/vpn-online.py)), статус 2-IP WARP, ловит тихое гашение DPI/ТСПУ, выпускает новые ключи и сам скидывает `.conf` + QR + `vpn://` в Telegram, умеет искать свежие проекты на GitHub ([`scripts/web-fetch.py`](scripts/web-fetch.py)).
- **Безопасность:** перед любым удалением/изменением показывает короткий план, спрашивает «Разрешаешь?», делает бэкап, применяет мягко без обрыва активных сессий и проверяет результат.
- **0 ₽/мес за n8n:** работает в отдельном Docker-контейнере на вашем VPS.

### Как поднять агента:
1. Импортируйте [`n8n/ssh-subworkflow.json`](n8n/ssh-subworkflow.json) и [`n8n/vpn-admin-agent-workflow.json`](n8n/vpn-admin-agent-workflow.json) в свой self-hosted `n8n`.
2. Подставьте свои credentials (Telegram Bot Token, OpenAI API Key, SSH-ключ) и замените `YOUR_TELEGRAM_CHAT_ID` в узле `Owner Only`.
3. Активируйте оба workflow и пишите/диктуйте/кидайте скриншоты боту в Telegram.

---

Если проект оказался полезным — ставьте ⭐ **Star**! Вопросы и предложения пишите в **Issues** или **Discussions**.
