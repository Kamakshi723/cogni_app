# Cogni — Research-Grounded RAG Backend

## Overview

Cogni uses Retrieval-Augmented Generation (RAG) to answer educational questions about cognitive training using research abstracts from PubMed.

The system combines:
- PubMed research papers
- Sentence Transformers embeddings
- ChromaDB vector database
- Google Gemini
- FastAPI

## Setup

Use Python 3.12.

From the project root:

```powershell
py -3.12 -m venv backend/rag_venv
.\backend\rag_venv\Scripts\python.exe -m pip install -r backend/rag/requirements.txt
```

## Generate the Vector Database

From the project root:

```powershell
.\backend\rag_venv\Scripts\python.exe backend/rag/ingest.py
```

This generates the local ChromaDB vector store from the included `research_papers.json` file.

## Configure Gemini

Set your own Gemini API key in the PowerShell terminal:

```powershell
$env:GEMINI_API_KEY = Read-Host "Enter Gemini API key"
```

Never commit API keys to GitHub or embed them in Flutter.

## Start FastAPI

From the project root:

```powershell
cd backend
.\rag_venv\Scripts\python.exe -m uvicorn main:app --port 8001
```

Open:

http://127.0.0.1:8001/docs

## RAG Endpoint

**POST** `/rag/query`

Request:

```json
{
  "question": "Why does the Stroop effect slow down reaction time?"
}
```

Response format:

```json
{
  "answer": "Research-grounded explanation with citations [1].",
  "sources": [
    {
      "number": 1,
      "title": "Research paper title",
      "pmid": "12345678",
      "url": "https://pubmed.ncbi.nlm.nih.gov/12345678/"
    }
  ]
}
```

## Flutter Integration

The Flutter frontend should send a POST request to `/rag/query` with a JSON question and display the returned answer and research sources.

The backend must be running and reachable from the device or emulator. `127.0.0.1` on a physical phone refers to the phone itself, not the development computer.

## Important Notes

- RAG is for educational explanations, not medical diagnosis.
- Gemini requires an API key and internet connectivity.
- The vector database must be generated locally after cloning.
- The Python virtual environment is not committed.
- The included research abstracts are the retrieval knowledge base.