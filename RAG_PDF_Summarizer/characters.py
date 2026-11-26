"""
Auto-extracts character names from the book (cached to disk) and runs
persona-grounded chat with a chosen character, using only passages that
are relevant to what's being asked.
"""
import json
import os

import config
import llm_backend
from ingest import get_collection


def _cache_path(book_id: str) -> str:
    os.makedirs(config.CHARACTERS_CACHE_DIR, exist_ok=True)
    return os.path.join(config.CHARACTERS_CACHE_DIR, f"{book_id}.json")


def extract_characters(book_id: str, force: bool = False):
    cache_file = _cache_path(book_id)
    if not force and os.path.exists(cache_file):
        with open(cache_file, "r", encoding="utf-8") as f:
            return json.load(f)

    collection = get_collection(book_id)
    docs = collection.get()["documents"]
    sample = "\n\n".join(docs[:30])  # early chunks usually introduce main characters

    prompt = (
        "List the main named characters that appear in this text. "
        'Reply with ONLY a JSON array of names, nothing else, e.g. ["Alice", "Bob"].\n\n'
        f"{sample}"
    )
    raw = llm_backend.generate(prompt, system="You extract structured data. Reply with valid JSON only.")

    try:
        cleaned = raw.strip().strip("```json").strip("```").strip()
        characters = json.loads(cleaned)
        characters = [c for c in characters if isinstance(c, str)]
    except (json.JSONDecodeError, ValueError):
        characters = []

    with open(cache_file, "w", encoding="utf-8") as f:
        json.dump(characters, f)
    return characters


def chat_as_character(book_id: str, character: str, user_message: str, history: list):
    collection = get_collection(book_id)
    results = collection.query(query_texts=[f"{character}: {user_message}"], n_results=4)
    docs = results.get("documents", [[]])[0]
    context = "\n\n".join(docs) if docs else "(no directly relevant passage found)"

    history_text = "\n".join(f"{h['role']}: {h['content']}" for h in history[-6:])
    system = (
        f"You are role-playing as {character}, a character from this book. "
        "Speak in a voice and with knowledge consistent with the passages below. "
        "Never reveal information the character wouldn't know, and never break character.\n\n"
        f"Relevant passages:\n{context}"
    )
    prompt = f"{history_text}\nuser: {user_message}\n{character}:"
    return llm_backend.generate(prompt, system=system)
