"""
Free, no-API-key web search fallback for when the book doesn't cover a question.
"""
from duckduckgo_search import DDGS


def search_web(query: str, max_results: int = 4):
    results = []
    with DDGS() as ddgs:
        for r in ddgs.text(query, max_results=max_results):
            results.append({
                "title": r.get("title", ""),
                "url": r.get("href", ""),
                "snippet": r.get("body", ""),
            })
    return results


def format_web_context(results):
    if not results:
        return "No web results found."
    parts = []
    for r in results:
        parts.append(f"- {r['title']} ({r['url']}): {r['snippet']}")
    return "\n".join(parts)
