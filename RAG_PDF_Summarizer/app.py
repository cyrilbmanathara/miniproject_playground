import os
import streamlit as st

import config
from ingest import ingest_pdf
import rag
import characters as char_module

st.set_page_config(page_title="Book RAG Chat", page_icon="📚", layout="wide")
st.title("📚 Book RAG Chat")
st.caption(
    "Upload a book or textbook PDF, then summarize it, quiz yourself, or chat with a "
    "character — grounded in the actual text, with web search as a fallback."
)

# ---------------- Sidebar: settings ----------------
with st.sidebar:
    st.header("Settings")

    backend_choice = st.radio(
        "LLM backend",
        options=["ollama", "cloud"],
        index=0 if config.LLM_BACKEND == "ollama" else 1,
        help="Ollama runs fully locally and free. Cloud uses a free-tier API "
             "(Groq/Gemini) — requires a key in .env.",
    )
    config.LLM_BACKEND = backend_choice

    if backend_choice == "cloud":
        provider_choice = st.radio(
            "Cloud provider", options=["groq", "gemini"],
            index=0 if config.CLOUD_PROVIDER == "groq" else 1,
        )
        config.CLOUD_PROVIDER = provider_choice
        if provider_choice == "groq" and not config.GROQ_API_KEY:
            st.warning("No GROQ_API_KEY found in .env")
        if provider_choice == "gemini" and not config.GEMINI_API_KEY:
            st.warning("No GEMINI_API_KEY found in .env")

    allow_web = st.checkbox("Allow web search fallback", value=True)

# ---------------- Upload & ingest ----------------
uploaded = st.file_uploader("Upload a PDF", type=["pdf"])

if uploaded:
    os.makedirs("uploaded_books", exist_ok=True)
    pdf_path = os.path.join("uploaded_books", uploaded.name)
    with open(pdf_path, "wb") as f:
        f.write(uploaded.getbuffer())

    with st.spinner("Ingesting and indexing the book..."):
        book_id = ingest_pdf(pdf_path)
    st.session_state["book_id"] = book_id
    st.success(f"Book indexed. ID: {book_id}")

book_id = st.session_state.get("book_id")

if not book_id:
    st.info("Upload a PDF to get started.")
    st.stop()

tabs = st.tabs(["💬 Q&A", "📝 Summary", "🎭 Character Chat", "🧠 Quiz Me"])

# ---------------- Q&A ----------------
with tabs[0]:
    st.subheader("Ask about the book")
    question = st.text_input("Your question", key="qa_question")
    if st.button("Ask", key="qa_button") and question:
        with st.spinner("Thinking..."):
            result = rag.answer_question(book_id, question, allow_web=allow_web)
        st.markdown(result["answer"])
        if result["source"] == "book":
            with st.expander("📖 Sources (from the book)"):
                for c in result["chunks"]:
                    st.markdown(f"**p.{c['page']}** (similarity {c['similarity']:.2f})\n\n{c['text'][:400]}...")
        elif result["source"] == "web":
            with st.expander("🌐 Sources (from the web)"):
                for r in result["results"]:
                    st.markdown(f"[{r['title']}]({r['url']})\n\n{r['snippet']}")

# ---------------- Summary ----------------
with tabs[1]:
    st.subheader("Summarize the book")
    focus = st.text_input("Optional: focus the summary on a topic", key="summary_focus")
    if st.button("Generate summary"):
        with st.spinner("Summarizing..."):
            summary = rag.summarize_book(book_id, focus=focus)
        st.markdown(summary)

# ---------------- Character chat ----------------
with tabs[2]:
    st.subheader("Chat with a character")
    if st.button("Detect characters"):
        with st.spinner("Reading the book to find characters..."):
            st.session_state["chars"] = char_module.extract_characters(book_id)

    chars = st.session_state.get("chars", [])
    if chars:
        chosen = st.selectbox("Pick a character", chars)
        if "char_history" not in st.session_state:
            st.session_state["char_history"] = {}
        history = st.session_state["char_history"].setdefault(chosen, [])

        for h in history:
            with st.chat_message(h["role"]):
                st.markdown(h["content"])

        msg = st.chat_input(f"Say something to {chosen}...")
        if msg:
            history.append({"role": "user", "content": msg})
            with st.spinner(f"{chosen} is responding..."):
                reply = char_module.chat_as_character(book_id, chosen, msg, history)
            history.append({"role": "assistant", "content": reply})
            st.rerun()
    else:
        st.caption("Click 'Detect characters' first.")

# ---------------- Quiz ----------------
with tabs[3]:
    st.subheader("Quiz me")
    topic = st.text_input("Optional: topic to quiz on", key="quiz_topic")
    if st.button("New question"):
        st.session_state["quiz"] = rag.generate_quiz_question(book_id, topic)

    quiz = st.session_state.get("quiz")
    if quiz:
        question_text = quiz["question_and_answer"].split("ANSWER:")[0]
        st.markdown(question_text)
        user_answer = st.text_input("Your answer", key="quiz_answer")
        if st.button("Check answer") and user_answer:
            with st.spinner("Checking..."):
                feedback = rag.check_answer(user_answer, quiz["source_text"], question_text)
            st.markdown(feedback)
