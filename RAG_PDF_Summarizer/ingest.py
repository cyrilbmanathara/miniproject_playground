"""
Turns an uploaded PDF into a persisted Chroma vector store.
Embeddings are always local (sentence-transformers) and free, regardless of
which LLM backend is chosen in config.py.
"""
import os
import hashlib
import fitz  # PyMuPDF
import chromadb
from chromadb.utils import embedding_functions
from langchain_text_splitters import RecursiveCharacterTextSplitter

import config


def _book_id(pdf_path: str) -> str:
    with open(pdf_path, "rb") as f:
        return hashlib.md5(f.read()).hexdigest()[:12]


def extract_text_by_page(pdf_path: str):
    doc = fitz.open(pdf_path)
    pages = []
    for i, page in enumerate(doc):
        text = page.get_text()
        if text.strip():
            pages.append({"page": i + 1, "text": text})
    doc.close()
    return pages


def chunk_pages(pages):
    splitter = RecursiveCharacterTextSplitter(
        chunk_size=config.CHUNK_SIZE,
        chunk_overlap=config.CHUNK_OVERLAP,
    )
    chunks = []
    for p in pages:
        for piece in splitter.split_text(p["text"]):
            chunks.append({"text": piece, "page": p["page"]})
    return chunks


def get_chroma_client():
    os.makedirs(config.VECTOR_DB_DIR, exist_ok=True)
    return chromadb.PersistentClient(path=config.VECTOR_DB_DIR)


def get_embedding_function():
    return embedding_functions.SentenceTransformerEmbeddingFunction(
        model_name=config.EMBED_MODEL_NAME
    )


def ingest_pdf(pdf_path: str) -> str:
    """Ingests a PDF and returns its book_id (also the Chroma collection name).
    If the book was already ingested, this is a cheap no-op."""
    book_id = _book_id(pdf_path)
    client = get_chroma_client()
    ef = get_embedding_function()
    collection = client.get_or_create_collection(name=f"book_{book_id}", embedding_function=ef)

    if collection.count() > 0:
        return book_id  # already ingested

    pages = extract_text_by_page(pdf_path)
    chunks = chunk_pages(pages)

    ids = [f"{book_id}_{i}" for i in range(len(chunks))]
    documents = [c["text"] for c in chunks]
    metadatas = [{"page": c["page"]} for c in chunks]

    batch = 100
    for i in range(0, len(documents), batch):
        collection.add(
            ids=ids[i:i + batch],
            documents=documents[i:i + batch],
            metadatas=metadatas[i:i + batch],
        )
    return book_id


def get_collection(book_id: str):
    client = get_chroma_client()
    ef = get_embedding_function()
    return client.get_collection(name=f"book_{book_id}", embedding_function=ef)
