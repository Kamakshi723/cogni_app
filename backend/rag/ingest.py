
import json
from pathlib import Path

import chromadb
from sentence_transformers import SentenceTransformer

RAG_DIR = Path(__file__).resolve().parent
RESEARCH_PATH = RAG_DIR / "research_papers.json"
VECTOR_STORE_PATH = RAG_DIR / "vector_store"

# Load collected PubMed research
with open(RESEARCH_PATH, "r", encoding="utf-8") as file:
    papers = json.load(file)

print("Research papers loaded:", len(papers))

documents = []
metadatas = []
ids = []

for paper in papers:
    pmid = paper.get("pmid")
    title = paper.get("title", "")
    abstract = paper.get("abstract", "").strip()

    if not pmid or not abstract:
        continue

    document = f"Title: {title}\n\nAbstract: {abstract}"

    documents.append(document)
    ids.append(f"pubmed_{pmid}")

    metadatas.append({
        "pmid": str(pmid),
        "title": title,
        "source": paper.get("source_url", ""),
        "year": str(paper.get("year", "Unknown")),
        "doi": paper.get("doi") or "",
        "topics": ", ".join(paper.get("topics", []))
    })

print("Documents ready for indexing:", len(documents))

if not documents:
    raise ValueError("No research documents available for indexing.")

# Generate embeddings
print("Loading embedding model...")
model = SentenceTransformer("all-MiniLM-L6-v2")

embeddings = model.encode(
    documents,
    batch_size=16,
    show_progress_bar=True
).tolist()

print("Embeddings generated:", len(embeddings))
print("Embedding dimensions:", len(embeddings[0]))

# Save research in ChromaDB
client = chromadb.PersistentClient(
    path=str(VECTOR_STORE_PATH)
)

collection_name = "cogni_research"

# Rebuild only the research collection

from chromadb.errors import NotFoundError

try:
    client.delete_collection(name=collection_name)
except NotFoundError:
    print("Collection does not exist yet. Creating a new one.")

collection = client.get_or_create_collection(
    name=collection_name
)

collection.upsert(
    ids=ids,
    documents=documents,
    embeddings=embeddings,
    metadatas=metadatas
)

print("\nResearch indexing completed!")
print("Total records:", collection.count())
print("Collection:", collection_name)
