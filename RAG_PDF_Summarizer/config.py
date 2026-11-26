import os
from dotenv import load_dotenv

load_dotenv()

# ---- LLM backend selection ----
# "ollama" -> free local model, no API key, requires Ollama installed & running
# "cloud"  -> free-tier hosted API (Groq or Gemini), requires an API key in .env
LLM_BACKEND = os.getenv("LLM_BACKEND", "ollama")  # "ollama" or "cloud"
CLOUD_PROVIDER = os.getenv("CLOUD_PROVIDER", "groq")  # "groq" or "gemini"

# ---- Ollama settings ----
OLLAMA_MODEL = os.getenv("OLLAMA_MODEL", "llama3.1")
OLLAMA_EMBED_MODEL = os.getenv("OLLAMA_EMBED_MODEL", "nomic-embed-text")
OLLAMA_HOST = os.getenv("OLLAMA_HOST", "http://localhost:11434")

# ---- Cloud API settings (both free-tier) ----
GROQ_API_KEY = os.getenv("GROQ_API_KEY", "")
GROQ_MODEL = os.getenv("GROQ_MODEL", "llama-3.1-8b-instant")

GEMINI_API_KEY = os.getenv("GEMINI_API_KEY", "")
GEMINI_MODEL = os.getenv("GEMINI_MODEL", "gemini-1.5-flash")

# ---- Embeddings (always local & free, regardless of LLM backend chosen above) ----
EMBED_MODEL_NAME = os.getenv("EMBED_MODEL_NAME", "sentence-transformers/all-MiniLM-L6-v2")

# ---- RAG settings ----
CHUNK_SIZE = 800
CHUNK_OVERLAP = 120
TOP_K = 4
# Below this similarity, the router falls back to web search instead of the book
SIMILARITY_THRESHOLD = float(os.getenv("SIMILARITY_THRESHOLD", "0.35"))

# ---- Storage ----
VECTOR_DB_DIR = os.getenv("VECTOR_DB_DIR", "chroma_db")
CHARACTERS_CACHE_DIR = os.getenv("CHARACTERS_CACHE_DIR", "characters_cache")
