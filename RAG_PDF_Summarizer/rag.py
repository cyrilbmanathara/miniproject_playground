"""
Core RAG logic: retrieval, the book-vs-web routing decision, and the prompt
templates for each mode (Q&A, summary, quiz). Every answer carries its own
sources so the UI can show exactly where a claim came from — that's the
actual anti-hallucination mechanism, not the retrieval alone.
"""
import config
import llm_backend
import web_search
from ingest import get_collection


def retrieve(book_id: str, query: str, top_k: int = None):
    top_k = top_k or config.TOP_K
    collection = get_collection(book_id)
    results = collection.query(query_texts=[query], n_results=top_k)

    chunks = []
    docs = results.get("documents", [[]])[0]
    metas = results.get("metadatas", [[]])[0]
    dists = results.get("distances", [[]])[0]
    for doc, meta, dist in zip(docs, metas, dists):
        similarity = 1 - dist  # chroma returns cosine distance by default
        chunks.append({"text": doc, "page": meta.get("page"), "similarity": similarity})
    return chunks


def answer_question(book_id: str, question: str, allow_web: bool = True):
    """Answers a question, routing to web search when book retrieval is weak."""
    chunks = retrieve(book_id, question)
    best_similarity = max((c["similarity"] for c in chunks), default=0)

    if chunks and best_similarity >= config.SIMILARITY_THRESHOLD:
        context = "\n\n".join(f"[p.{c['page']}] {c['text']}" for c in chunks)
        prompt = (
            "Answer the question using ONLY the context below. "
            "Cite page numbers in your answer like (p.X). "
            "If the context doesn't fully answer it, say so explicitly.\n\n"
            f"Context:\n{context}\n\nQuestion: {question}"
        )
        answer = llm_backend.generate(
            prompt,
            system="You are a careful study assistant. Never state facts not present in the given context.",
        )
        return {"answer": answer, "source": "book", "chunks": chunks}

    if allow_web:
        results = web_search.search_web(question)
        web_context = web_search.format_web_context(results)
        prompt = (
            "The book didn't have enough information to answer this question. "
            "Answer using the web results below and cite the source titles.\n\n"
            f"Web results:\n{web_context}\n\nQuestion: {question}"
        )
        answer = llm_backend.generate(
            prompt,
            system="You are a careful research assistant. Only use the given web results, and say if they're insufficient.",
        )
        return {"answer": answer, "source": "web", "results": results}

    return {"answer": "I couldn't find this in the book, and web search is disabled.", "source": "none"}


def summarize_book(book_id: str, focus: str = ""):
    collection = get_collection(book_id)
    all_docs = collection.get()["documents"]
    sample = "\n\n".join(all_docs[:40])  # keep prompt manageable for very long books
    focus_note = f" Focus especially on: {focus}." if focus else ""
    prompt = (
        "Summarize the following book excerpts in a clear, structured way "
        f"(main themes, key points, structure).{focus_note}\n\n{sample}"
    )
    return llm_backend.generate(
        prompt,
        system="You are a precise summarizer. Only summarize what's given; don't add outside facts.",
    )


def generate_quiz_question(book_id: str, topic: str = ""):
    query = topic or "key concept"
    chunks = retrieve(book_id, query, top_k=1)
    if not chunks:
        return None
    chunk = chunks[0]
    prompt = (
        "Based ONLY on this passage, write one quiz question (with the correct answer "
        "kept separate, labeled 'ANSWER:') that tests understanding of it.\n\n"
        f"Passage (p.{chunk['page']}): {chunk['text']}"
    )
    result = llm_backend.generate(prompt, system="You are a teacher writing a comprehension question.")
    return {"question_and_answer": result, "source_page": chunk["page"], "source_text": chunk["text"]}


def check_answer(user_answer: str, source_text: str, question: str):
    prompt = (
        f"Passage: {source_text}\n\nQuestion: {question}\n\nStudent's answer: {user_answer}\n\n"
        "Judge if the student's answer is correct based on the passage, and explain briefly."
    )
    return llm_backend.generate(prompt, system="You are a fair, encouraging teacher grading a short answer.")
