"""
Unified LLM interface. Swap backends by changing LLM_BACKEND in .env / config.py —
nothing else in the app needs to change.
"""
import config


def generate(prompt: str, system: str = "") -> str:
    if config.LLM_BACKEND == "ollama":
        return _generate_ollama(prompt, system)
    elif config.LLM_BACKEND == "cloud":
        if config.CLOUD_PROVIDER == "groq":
            return _generate_groq(prompt, system)
        elif config.CLOUD_PROVIDER == "gemini":
            return _generate_gemini(prompt, system)
        else:
            raise ValueError(f"Unknown CLOUD_PROVIDER: {config.CLOUD_PROVIDER}")
    else:
        raise ValueError(f"Unknown LLM_BACKEND: {config.LLM_BACKEND}")


def _generate_ollama(prompt: str, system: str) -> str:
    import ollama
    messages = []
    if system:
        messages.append({"role": "system", "content": system})
    messages.append({"role": "user", "content": prompt})
    response = ollama.chat(model=config.OLLAMA_MODEL, messages=messages)
    return response["message"]["content"]


def _generate_groq(prompt: str, system: str) -> str:
    from groq import Groq
    if not config.GROQ_API_KEY:
        raise RuntimeError("GROQ_API_KEY is missing. Add it to your .env file.")
    client = Groq(api_key=config.GROQ_API_KEY)
    messages = []
    if system:
        messages.append({"role": "system", "content": system})
    messages.append({"role": "user", "content": prompt})
    response = client.chat.completions.create(model=config.GROQ_MODEL, messages=messages)
    return response.choices[0].message.content


def _generate_gemini(prompt: str, system: str) -> str:
    import google.generativeai as genai
    if not config.GEMINI_API_KEY:
        raise RuntimeError("GEMINI_API_KEY is missing. Add it to your .env file.")
    genai.configure(api_key=config.GEMINI_API_KEY)
    model = genai.GenerativeModel(config.GEMINI_MODEL, system_instruction=system or None)
    response = model.generate_content(prompt)
    return response.text
