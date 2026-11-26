A learning tool which uses RAG (Retrieval Augmented Generation) to ingest a pdf, and then answer questions, summarise the pdf as a chatbot.

# 📚 RAG PDF Summarizer Chat

Upload a book or textbook PDF, then:

- **Ask questions** about it, with answers grounded in the text and page citations
- **Summarize** the whole book or a specific topic
- **Chat with a character** from the book, auto-detected from the text
- **Get quizzed** on the material, with your answers checked against the source

Everything uses free tools, so it costs nothing to run.

## How it avoids making things up

Each answer is built from passages retrieved from your book (RAG), and those passages are shown next to the answer. If the book doesn't contain enough to answer, the app searches the web (DuckDuckGo, no key needed) and labels the answer as coming from the web, with links.

## Quick start

You need [Python 3.10+](https://www.python.org/downloads/). On Windows, tick **"Add Python to PATH"** during install.

```bash
git clone https://github.com/<your-username>/book-rag-chat.git
cd book-rag-chat
```

Then pick your LLM backend (see the next section) and launch:

**Windows:** double-click `start.bat`

**Mac / Linux:**
```bash
bash start.sh
```

The first launch creates a virtual environment, installs the dependencies (a few minutes and a few GB, so make sure you have the disk space), and creates your `.env` file. Later launches start in seconds. The app opens in your browser at `http://localhost:8501`. If Streamlit asks for an email on first run, just press Enter.

## Setting up Ollama (for local mode)

Ollama runs the AI model on your own computer, so it's free and needs no API key. Skip this section if you're using the cloud backend (Groq or Gemini).

### 1. Install Ollama

Download the installer for your system from [ollama.com/download](https://ollama.com/download) and run it. On Windows and Mac, Ollama starts in the background automatically and shows an icon in the system tray / menu bar.

### 2. Check that it installed

Open a terminal (Command Prompt on Windows) and run:

```bash
ollama --version
```

If it prints a version number, you're set. If you get "not recognized", close and reopen the terminal, or restart your computer.

### 3. Download the two models

```bash
ollama pull llama3.1
ollama pull nomic-embed-text
```

- `llama3.1` is the chat model that writes the answers (about 4-5 GB).
- `nomic-embed-text` is a small helper model (about 270 MB).

This only needs to be done once. Check that both are there with `ollama list`.

### 4. Make sure `.env` uses Ollama

In your `.env` file, this should be set (it is by default):

```
LLM_BACKEND=ollama
```

Then run `start.bat` as usual.

### Requirements and tips

- **Disk space:** about 5 GB for the models, on top of the project's own dependencies.
- **Memory:** 8 GB of RAM is the minimum, 16 GB is more comfortable. A dedicated GPU makes answers much faster, but it also works on CPU, just more slowly.
- **Moving the models to another drive:** set an environment variable called `OLLAMA_MODELS` to a folder on that drive (for example `D:\ollama-models`), then restart Ollama *before* pulling the models.
- **Ollama must be running** while you use the app. If you see a connection error, open the Ollama app, or run `ollama serve` in a separate terminal and leave it open.
- **Out-of-memory or crash errors:** close other heavy programs, or switch to the cloud backend in the app's sidebar.
- **Want a lighter model?** Run `ollama pull llama3.2:3b` and set `OLLAMA_MODEL=llama3.2:3b` in `.env`. It's smaller and faster, but its answers are usually less accurate.

## Choose your LLM backend

Edit `.env` (created automatically on first launch), or switch in the app's sidebar.

### Option A: Local with Ollama (free, no API key)

1. Install [Ollama](https://ollama.com).
2. Pull the models:
   ```bash
   ollama pull llama3.1
   ollama pull nomic-embed-text
   ```
3. Keep `LLM_BACKEND=ollama` in `.env`. Make sure Ollama is running (the desktop app, or `ollama serve`).

Needs a reasonably capable computer. The llama3.1 model is about 4-5 GB.

### Option B: Cloud free tier (no local compute)

1. Get a free key from [Groq](https://console.groq.com) or [Google AI Studio](https://aistudio.google.com/app/apikey).
2. In `.env`:
   ```
   LLM_BACKEND=cloud
   CLOUD_PROVIDER=groq
   GROQ_API_KEY=your_key_here
   ```

Never commit your `.env` file. It is already listed in `.gitignore`.

## Using the app

1. **Upload a PDF** at the top of the page. The first time, it is split into chunks and indexed. Uploading the same book again is instant.
2. Use the tabs:
   - **💬 Q&A**: ask anything. Expand *Sources* to see the exact book pages (or web links) behind the answer.
   - **📝 Summary**: generate an overview, optionally focused on a topic.
   - **🎭 Character Chat**: click *Detect characters*, pick one, and talk to them. Works best with novels and stories.
   - **🧠 Quiz Me**: get a question generated from a passage in the book, type your answer, and get it checked.
3. Use the sidebar to switch backends or turn off the web search fallback.

Text-based PDFs work best. Scanned PDFs (images of pages) have no extractable text and need OCR first.

## Manual setup (if you prefer not to use the launcher)

```bash
python -m venv venv
venv\Scripts\activate          # Windows
source venv/bin/activate       # Mac / Linux
pip install -r requirements.txt
cp .env.example .env           # Windows: copy .env.example .env
streamlit run app.py
```

## Troubleshooting

| Problem | Fix |
|---|---|
| `'streamlit' is not recognized` | The virtual environment isn't active. Use the launcher, or activate the venv first, or run `python -m streamlit run app.py`. |
| Connection error in local mode | Ollama isn't running. Open the Ollama app or run `ollama serve`. |
| Missing API key warning | Add the key to `.env` and restart the app. |
| Character list comes back empty | Try a book with named characters, or click *Detect characters* again. |
| Dependencies changed | Delete `venv/.deps_installed` and relaunch to reinstall. |

## Project structure

```
book-rag-chat/
├── app.py            # Streamlit UI
├── ingest.py         # PDF → chunks → Chroma vector store
├── rag.py            # Retrieval, book/web routing, summary and quiz logic
├── web_search.py     # DuckDuckGo fallback search
├── characters.py     # Character detection and persona chat
├── llm_backend.py    # One interface for Ollama, Groq and Gemini
├── config.py         # Settings
├── start.bat         # Windows launcher
├── start.sh          # Mac / Linux launcher
├── requirements.txt
├── .env.example
└── .gitignore
```

## Deploying a live demo (optional, free)

Use [Streamlit Community Cloud](https://share.streamlit.io) or Hugging Face Spaces with the **cloud backend** (Ollama can't run on free hosts). Add your API key as a **secret** in the platform's dashboard, not in the repo.


