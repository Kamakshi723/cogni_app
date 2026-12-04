import json
from pathlib import Path

import chromadb
from chromadb.errors import NotFoundError
from sentence_transformers import SentenceTransformer

RAG_DIR = Path(__file__).resolve().parent
RESEARCH_PATH = RAG_DIR / "research_papers.json"
SYSTEM_KB_PATH = RAG_DIR / "cogni_knowledge.json"
VECTOR_STORE_PATH = RAG_DIR / "vector_store"


def rebuild_index() -> int:
    papers = []
    if RESEARCH_PATH.exists():
        with open(RESEARCH_PATH, "r", encoding="utf-8") as file:
            papers.extend(json.load(file))

    if SYSTEM_KB_PATH.exists():
        with open(SYSTEM_KB_PATH, "r", encoding="utf-8") as file:
            sys_docs = json.load(file)
            for d in sys_docs:
                d["is_system_doc"] = True
            papers.extend(sys_docs)

    print("Total source documents loaded:", len(papers))

    documents = []
    metadatas = []
    ids = []
    seen_ids = set()

    for paper in papers:
        pmid = str(paper.get("pmid", "")).strip()
        title = paper.get("title", "").strip()
        abstract = paper.get("abstract", "").strip()
        year = str(paper.get("year", "Unknown")).strip()
        topics = ", ".join(paper.get("topics", []))

        if not pmid or not abstract:
            continue

        doc_id = f"doc_{pmid}"
        if doc_id in seen_ids:
            continue
        seen_ids.add(doc_id)

        document = f"Title: {title}\nYear: {year}\nTopics: {topics}\n\nAbstract: {abstract}"

        documents.append(document)
        ids.append(doc_id)

        metadatas.append(
            {
                "pmid": pmid,
                "title": title,
                "source": paper.get("source_url", ""),
                "year": year,
                "doi": paper.get("doi") or "",
                "topics": topics,
                "is_system_doc": bool(paper.get("is_system_doc", False)),
            }
        )

    print("Documents ready for indexing:", len(documents))
    if not documents:
        raise ValueError("No research documents available for indexing.")

    print("Loading embedding model (all-MiniLM-L6-v2)...")
    model = SentenceTransformer("all-MiniLM-L6-v2")

    embeddings = model.encode(
        documents,
        batch_size=32,
        show_progress_bar=True,
    ).tolist()

    print("Embeddings generated:", len(embeddings), "dims:", len(embeddings[0]))

    client = chromadb.PersistentClient(path=str(VECTOR_STORE_PATH))
    collection_name = "cogni_research"

    try:
        client.delete_collection(name=collection_name)
    except NotFoundError:
        print("Collection does not exist yet. Creating a new one.")

    collection = client.get_or_create_collection(name=collection_name)

    # Upsert in batches to stay safe on large corpora
    batch_size = 100
    for i in range(0, len(ids), batch_size):
        collection.upsert(
            ids=ids[i : i + batch_size],
            documents=documents[i : i + batch_size],
            embeddings=embeddings[i : i + batch_size],
            metadatas=metadatas[i : i + batch_size],
        )

    total = collection.count()
    print("\nResearch indexing completed!")
    print("Total records in ChromaDB:", total)
    return total


if __name__ == "__main__":
    rebuild_index()
