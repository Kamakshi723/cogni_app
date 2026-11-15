
from pathlib import Path

import chromadb
from sentence_transformers import SentenceTransformer

RAG_DIR = Path(__file__).resolve().parent
VECTOR_STORE_PATH = RAG_DIR / "vector_store"

print("Loading embedding model...")
model = SentenceTransformer("all-MiniLM-L6-v2")

client = chromadb.PersistentClient(
    path=str(VECTOR_STORE_PATH)
)

collection = client.get_collection(
    name="cogni_research"
)


def retrieve(query, top_k=3):
    query_embedding = model.encode(query).tolist()

    results = collection.query(
        query_embeddings=[query_embedding],
        n_results=top_k,
        include=["documents", "metadatas", "distances"]
    )

    return results


if __name__ == "__main__":
    questions = [
        "Why is my reaction time slower in the Stroop game?",
        "How does working memory affect sequence recall?",
        "Why do I forget objects in visual memory games?",
        "Does practicing cognitive games improve intelligence?"
    ]

    for question in questions:
        print("\n" + "=" * 65)
        print("QUESTION:", question)

        results = retrieve(question, top_k=3)

        for index, metadata in enumerate(
            results["metadatas"][0],
            start=1
        ):
            print(f"\nResult {index}")
            print("Title:", metadata["title"])
            print("Topics:", metadata["topics"])
            print("Year:", metadata["year"])
            print("Source:", metadata["source"])
            print(
                "Distance:",
                round(results["distances"][0][index - 1], 4)
            )
