import os
from pathlib import Path

try:
    from dotenv import load_dotenv

    backend_dir = Path(__file__).resolve().parent.parent
    load_dotenv(backend_dir / ".env", override=True)
    load_dotenv(backend_dir.parent / ".env", override=True)
except Exception:
    pass

from google import genai
from google.genai import types
from rag.retriever import retrieve

# Verified live Gemini model candidates with automatic tier fallback
MODEL_CANDIDATES = [
    os.getenv("GEMINI_MODEL", "gemini-3.5-flash-lite"),
    "gemini-3.5-flash",
    "gemini-2.5-flash",
    "gemini-2.5-flash-lite",
]


def _format_source_url(pmid: str, metadata: dict) -> str:
    explicit_source = str(metadata.get("source", "")).strip()
    if explicit_source:
        return explicit_source
    if pmid.isdigit():
        return f"https://pubmed.ncbi.nlm.nih.gov/{pmid}/"
    return "https://github.com/Kamakshi723/cogni_app"


def answer_question(question: str, top_k: int = 6, history: list[dict] | None = None):
    """
    Hybrid RAG answering pipeline built for academic viva & panel defense:
    1. Retrieves top-k hybrid semantic + lexical + recent (2023-2026) documents.
    2. Accepts optional prior conversation history for panel follow-up questions.
    3. Synthesizes clear, citation-backed responses without dead-end refusals.
    """
    api_key = os.getenv("GEMINI_API_KEY")
    if api_key:
        api_key = api_key.strip().strip('"').strip("'")

    if not api_key:
        raise RuntimeError(
            "GEMINI_API_KEY is missing. Configure it in PowerShell or backend/.env"
        )

    if not question.strip():
        raise ValueError("Question cannot be empty.")

    # STEP 1: Hybrid retrieval from ChromaDB (PubMed + Cogni architecture specs)
    results = retrieve(question, top_k=top_k)

    documents = results["documents"][0]
    metadatas = results["metadatas"][0]

    # STEP 2: Build structured evidence context
    context_parts = []
    sources = []

    for index, (document, metadata) in enumerate(zip(documents, metadatas), start=1):
        pmid = str(metadata.get("pmid", ""))
        title = metadata.get("title", "Unknown")
        year = metadata.get("year", "Unknown")
        url = _format_source_url(pmid, metadata)

        context_parts.append(
            f"Research Source [{index}]\n"
            f"Title: {title}\n"
            f"Year: {year}\n"
            f"ID/PMID: {pmid}\n"
            f"Content:\n{document}"
        )

        sources.append(
            {
                "number": index,
                "title": f"{title} ({year})" if year and year != "Unknown" else title,
                "pmid": pmid,
                "url": url,
            }
        )

    context = "\n\n".join(context_parts) if context_parts else "No direct corpus chunks matched."

    history_block = ""
    if history:
        turns = []
        for turn in history[-6:]:
            role = "Panel/User" if turn.get("role") == "user" else "Cogni Assistant"
            content = str(turn.get("content", "")).strip()
            if content:
                turns.append(f"{role}: {content[:500]}")
        if turns:
            history_block = "\nRECENT CONVERSATION CONTEXT:\n" + "\n".join(turns) + "\n"

    # STEP 3: Panel-Ready Grounded Synthesis Prompt
    prompt = f"""
You are Cogni's Senior Cognitive Science & Applied AI Research Assistant assisting during live user education and academic/viva panel Q&A.

GOAL:
Give a clear, thorough, scientifically accurate answer to EVERY question asked (including follow-ups, technical ML/architecture questions, recent 2023-2026 findings, or clinical neuroscience questions).

GROUNDING & CITATION RULES:
1. Prioritize the RETRIEVED EVIDENCE below and cite supporting sources inline as [1], [2], etc., noting recent publication years (e.g., 2024-2026) when relevant.
2. Never fabricate citations or invent fake PMIDs/statistics.
3. If a question asks about broader cognitive neuroscience, statistical modeling, machine learning, or non-linear dynamics not completely covered inside the retrieved abstracts:
   - First cite whichever retrieved source(s) [1..{len(sources)}] connect to the topic, AND
   - Then provide a concise, accurate explanation under a clear subheading **"Scientific & Technical Context"** using established domain knowledge so the user or panel member receives a complete, helpful answer rather than a refusal.
4. Mention conflicting/mixed evidence objectively (e.g., near-transfer vs far-transfer debate).
5. Clinical safety: Never diagnose medical/neurological conditions or claim game scores directly measure IQ.
6. Format cleanly with short bullet points or bold key terms for easy reading during live demonstrations.
{history_block}
CURRENT QUESTION:
{question}

RETRIEVED EVIDENCE ({len(sources)} ranked sources):
{context}
"""

    client = genai.Client(
        api_key=api_key,
        http_options=types.HttpOptions(
            timeout=35000,
            retry_options=types.HttpRetryOptions(attempts=1),
        ),
    )

    answer = None
    last_error = None
    try:
        for model_name in MODEL_CANDIDATES:
            try:
                print(f"Sending request to Gemini ({model_name})...", flush=True)
                response = client.models.generate_content(
                    model=model_name,
                    contents=prompt,
                )
                answer = response.text
                if answer:
                    print(f"Gemini response received from {model_name}!", flush=True)
                    break
            except Exception as e:
                print(f"Model {model_name} failed: {e}")
                last_error = e

        if not answer and last_error:
            raise last_error
    finally:
        client.close()

    if not answer:
        answer = "Gemini did not generate an answer. Please try again."

    return {
        "answer": answer,
        "sources": sources,
    }


if __name__ == "__main__":
    question = "How does adaptive ML difficulty and non-linear learning relate to cognitive training?"
    result = answer_question(question)
    print(result["answer"])
    print("\nSources:")
    for s in result["sources"]:
        print(f"[{s['number']}] {s['title']} -> {s['url']}")
