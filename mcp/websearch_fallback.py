# /// script
# requires-python = ">=3.10"
# dependencies = [
#   "mcp>=2.0.0",
#   "ddgs>=9.0.0",
# ]
# ///
"""Fallback web search MCP server (DuckDuckGo by default, local SearXNG if running)."""

import contextlib
import json
import logging
import os
import sys
import urllib.error
import urllib.parse
import urllib.request

logging.basicConfig(stream=sys.stderr, level=logging.WARNING)

from ddgs import DDGS
from mcp.server.mcpserver import MCPServer

SEARXNG_URL = os.environ.get("SEARXNG_URL", "http://127.0.0.1:8888").rstrip("/")

mcp = MCPServer("websearch-fallback")


def _search_searxng(query: str, max_results: int) -> list[dict] | None:
    url = f"{SEARXNG_URL}/search?{urllib.parse.urlencode({'q': query, 'format': 'json'})}"
    req = urllib.request.Request(url, headers={"User-Agent": "qwen-websearch-fallback/1.0"})
    try:
        with urllib.request.urlopen(req, timeout=5) as resp:
            data = json.loads(resp.read().decode("utf-8"))
    except (urllib.error.URLError, TimeoutError, OSError, json.JSONDecodeError):
        return None

    results = []
    for item in data.get("results", [])[:max_results]:
        results.append(
            {
                "title": item.get("title", ""),
                "url": item.get("url", ""),
                "snippet": item.get("content", ""),
                "source": "searxng",
            }
        )
    return results


def _search_ddg(query: str, max_results: int, timelimit: str | None) -> list[dict]:
    kwargs = {"max_results": max_results}
    if timelimit in {"d", "w", "m", "y"}:
        kwargs["timelimit"] = timelimit
    with contextlib.redirect_stdout(sys.stderr):
        raw = DDGS().text(query, **kwargs)
    return [
        {
            "title": item.get("title", ""),
            "url": item.get("href", ""),
            "snippet": item.get("body", ""),
            "source": "duckduckgo",
        }
        for item in (raw or [])
    ]


@mcp.tool()
def fallback_websearch(
    query: str,
    max_results: int = 5,
    timelimit: str | None = None,
    backend: str = "auto",
) -> str:
    """Fallback web search when built-in websearch (Exa) fails or hits rate limits.

    Uses local SearXNG (if running at SEARXNG_URL) and otherwise searches DuckDuckGo.

    Args:
        query: Search query string.
        max_results: Number of results to return (1-15, default 5).
        timelimit: Optional freshness filter for DuckDuckGo: 'd' (day), 'w' (week), 'm' (month), 'y' (year).
        backend: 'auto' (try local SearXNG if running, else DuckDuckGo), 'duckduckgo', or 'searxng'.
    """
    limit = max(1, min(int(max_results), 15))
    results: list[dict] | None = None

    if backend in ("auto", "searxng"):
        results = _search_searxng(query, limit)
        if backend == "searxng" and results is None:
            return f"SearXNG is not reachable at {SEARXNG_URL}. Start it first or use backend='duckduckgo'."

    if results is None:
        try:
            results = _search_ddg(query, limit, timelimit)
        except Exception as exc:
            return f"DuckDuckGo search failed: {exc}"

    if not results:
        return "No results found."

    lines = []
    for idx, r in enumerate(results, 1):
        lines.append(f"{idx}. {r['title']}\n   URL: {r['url']}\n   {r['snippet']}")
    lines.append(f"\n[provider: {results[0]['source']}]")
    return "\n\n".join(lines)


if __name__ == "__main__":
    if len(sys.argv) >= 3 and sys.argv[1] == "--test":
        print(fallback_websearch(" ".join(sys.argv[2:]), max_results=3))
    else:
        mcp.run()
