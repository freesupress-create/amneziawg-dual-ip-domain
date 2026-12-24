#!/usr/bin/env python3
"""Lightweight CLI helper for the AI agent to search/read GitHub repos and web pages."""
import sys, re, json, urllib.request, urllib.parse, html

if len(sys.argv) < 2:
    print("Usage: web-fetch <url> [max_chars] | web-fetch gh-search <query> | web-fetch gh-repo <owner/repo>")
    sys.exit(1)

UA = {"User-Agent": "SelfHostedAdminBot/1.0"}

def fetch(url, timeout=15):
    req = urllib.request.Request(url, headers=UA)
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return r.read().decode("utf-8", errors="ignore")

mode = sys.argv[1]
if mode == "gh-search" and len(sys.argv) >= 3:
    q = urllib.parse.quote(" ".join(sys.argv[2:]))
    data = json.loads(fetch(f"https://api.github.com/search/repositories?q={q}&sort=stars&per_page=8"))
    for it in data.get("items", []):
        print(f"- {it['full_name']} (★{it['stargazers_count']}) | upd {it['updated_at'][:10]} | {it.get('description') or ''}")
        print(f"  {it['html_url']}")
elif mode == "gh-repo" and len(sys.argv) >= 3:
    repo = sys.argv[2].strip("/")
    info = json.loads(fetch(f"https://api.github.com/repos/{repo}"))
    print(f"REPO: {info['full_name']} | ★{info['stargazers_count']} | updated: {info['updated_at']} | branch: {info['default_branch']}")
    print(f"DESC: {info.get('description')}")
    try:
        rel = json.loads(fetch(f"https://api.github.com/repos/{repo}/releases/latest"))
        print(f"LATEST RELEASE: {rel.get('tag_name')} ({(rel.get('published_at') or '')[:10]})")
    except Exception:
        pass
    try:
        readme = fetch(f"https://raw.githubusercontent.com/{repo}/{info['default_branch']}/README.md")
        print("\n=== README (first 4000 chars) ===\n" + readme[:4000])
    except Exception:
        pass
else:
    url = mode
    max_chars = int(sys.argv[2]) if len(sys.argv) >= 3 else 5000
    raw = fetch(url)
    txt = re.sub(r"(?is)<(script|style|noscript)[^>]*>.*?</\1>", " ", raw)
    txt = re.sub(r"(?s)<[^>]+>", " ", txt)
    txt = html.unescape(txt)
    txt = re.sub(r"[ \t]+", " ", txt)
    txt = re.sub(r"\n\s*\n+", "\n\n", txt).strip()
    print(txt[:max_chars])
