import re
import threading
from pathlib import Path

import chromadb
from sentence_transformers import SentenceTransformer

RAG_DIR = Path(__file__).resolve().parent
VECTOR_STORE_PATH = RAG_DIR / "vector_store"

_lock = threading.Lock()
_model: SentenceTransformer | None = None
_client: chromadb.PersistentClient | None = None
_collection = None

_STOPWORDS = {
    "what", "why", "how", "when", "where", "which", "does", "do", "is", "are",
    "the", "and", "for", "with", "that", "this", "from", "into", "about",
    "can", "will", "could", "would", "should", "have", "has", "been", "being",
    "your", "our", "you", "they", "their", "them", "than", "more", "most",
}


def _get_model() -> SentenceTransformer:
    global _model
    if _model is None:
        with _lock:
            if _model is None:
                print("Loading embedding model (all-MiniLM-L6-v2)...", flush=True)
                _model = SentenceTransformer("all-MiniLM-L6-v2")
    return _model


def _get_collection(refresh: bool = False):
    global _client, _collection
    with _lock:
        if _client is None:
            _client = chromadb.PersistentClient(path=str(VECTOR_STORE_PATH))
        if _collection is None or refresh:
            _collection = _client.get_collection(name="cogni_research")
    return _collection


def warmup() -> dict:
    """Warm up the embedding model and ChromaDB collection without blocking Uvicorn startup."""
    model = _get_model()
    collection = _get_collection(refresh=True)
    return {
        "model_loaded": model is not None,
        "corpus_count": collection.count(),
    }


def is_ready() -> bool:
    return _model is not None and _collection is not None


def get_corpus_stats() -> dict:
    try:
        col = _get_collection()
        return {"corpus_count": col.count(), "ready": _model is not None}
    except Exception as exc:
        return {"corpus_count": 0, "ready": False, "error": str(exc)}


def _tokenize(text: str) -> set[str]:
    tokens = re.findall(r"[a-z0-9]{3,}", text.lower())
    return {t for t in tokens if t not in _STOPWORDS}


def _parse_year(year_str: str) -> int:
    match = re.search(r"(19|20)\d{2}", str(year_str))
    return int(match.group(0)) if match else 2000


def retrieve(query: str, top_k: int = 6):
    """
    Hybrid dense + lexical + recency re-ranking retrieval over ChromaDB.
    Returns standard Chroma-shaped dictionary: documents, metadatas, distances.
    """
    model = _get_model()
    collection = _get_collection()
    total_docs = collection.count()
    if total_docs == 0:
        return {"documents": [[]], "metadatas": [[]], "distances": [[]]}

    query_embedding = model.encode(query).tolist()
    candidate_k = min(total_docs, max(top_k * 3, 18))

    raw = collection.query(
        query_embeddings=[query_embedding],
        n_results=candidate_k,
        include=["documents", "metadatas", "distances"],
    )

    docs = raw["documents"][0] if raw.get("documents") else []
    metas = raw["metadatas"][0] if raw.get("metadatas") else []
    dists = raw["distances"][0] if raw.get("distances") else []

    query_tokens = _tokenize(query)
    scored_candidates = []

    for doc, meta, dist in zip(docs, metas, dists):
        # Convert L2/cosine distance to bounded semantic similarity score
        semantic_score = 1.0 / (1.0 + max(0.0, float(dist)))

        # Lexical overlap bonus (boosts exact technical terms / game names / ML terms)
        doc_tokens = _tokenize(f"{meta.get('title', '')} {meta.get('topics', '')} {doc[:600]}")
        lexical_overlap = (
            len(query_tokens & doc_tokens) / max(1, len(query_tokens))
            if query_tokens
            else 0.0
        )

        # Recency bonus encouraging 2023-2026 studies when similarly relevant
        year_int = _parse_year(meta.get("year", "2000"))
        if year_int >= 2025:
            recency_bonus = 0.08
        elif year_int >= 2023:
            recency_bonus = 0.05
        elif year_int >= 2020:
            recency_bonus = 0.02
        else:
            recency_bonus = 0.0

        combined_score = semantic_score + 0.22 * lexical_overlap + recency_bonus
        scored_candidates.append((combined_score, doc, meta, dist))

    scored_candidates.sort(key=lambda item: item[0], reverse=True)
    selected = scored_candidates[:top_k]

    return {
        "documents": [[item[1] for item in selected]],
        "metadatas": [[item[2] for item in selected]],
        "distances": [[item[3] for item in selected]],
    }


if __name__ == "__main__":
    questions = [
        "Why is my reaction time slower in the Stroop game?",
        "How does adaptive ML difficulty improve neuroplasticity?",
        "Why do non-linear learning curves happen in reaction time tasks?",
        "Does practicing cognitive games improve intelligence?",
    ]

    for question in questions:
        print("\n" + "=" * 65)
        print("QUESTION:", question)

        results = retrieve(question, top_k=5)

        for index, metadata in enumerate(results["metadatas"][0], start=1):
            print(f"\nResult {index}")
            print("Title:", metadata.get("title", "Unknown"))
            print("Topics:", metadata.get("topics", ""))
            print("Year:", metadata.get("year", "Unknown"))
            print("Source:", metadata.get("source", ""))
            print("Distance:", round(results["distances"][0][index - 1], 4))
