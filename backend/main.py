
import os
import threading
from pathlib import Path
try:
    from dotenv import load_dotenv
    load_dotenv(Path(__file__).resolve().parent / ".env", override=True)
    load_dotenv(Path(__file__).resolve().parent.parent / ".env", override=True)
except Exception:
    pass

from fastapi import HTTPException
from pydantic import BaseModel, Field
from rag.rag_pipeline import answer_question
from rag.retriever import warmup as warmup_rag, get_corpus_stats
from fastapi.middleware.cors import CORSMiddleware
from fastapi import FastAPI
from typing import Literal
from contextlib import asynccontextmanager

from ml.game_performance import evaluate_game
from ml.nonlinear_analytics import analyze_session_curves
from ml.train_models import BENCHMARKS_PATH
from database.db import initialize_database, save_cognitive_session


@asynccontextmanager
async def lifespan(app: FastAPI):
    initialize_database()
    # Warm up embeddings + vector store in background so port 8001 binds immediately
    threading.Thread(target=warmup_rag, daemon=True).start()
    yield


app = FastAPI(
    title="Cogni Backend API",
    lifespan=lifespan,
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=False,
    allow_methods=["*"],
    allow_headers=["*"],
)


class GameResult(BaseModel):
    accuracy: float = Field(ge=0, le=100)
    response_time: float = Field(gt=0)
    difficulty: Literal["Easy", "Medium", "Hard"]
    baseline_time: float = Field(gt=0)

    # Optional so existing Flutter requests still work.
    session_id: str | None = Field(default=None, min_length=1)


@app.get("/")
def home():
    stats = get_corpus_stats()
    return {
        "message": "Cogni Backend is running successfully!",
        "rag_ready": stats.get("ready", False),
        "corpus_count": stats.get("corpus_count", 0),
    }


@app.get("/health")
def health():
    stats = get_corpus_stats()
    return {
        "status": "ok",
        "rag_ready": stats.get("ready", False),
        "corpus_count": stats.get("corpus_count", 0),
    }


@app.post("/evaluate-game")
def evaluate_game_endpoint(result: GameResult):
    evaluation = evaluate_game(
        accuracy=result.accuracy,
        response_time=result.response_time,
        difficulty=result.difficulty,
        baseline_time=result.baseline_time,
    )

    # Save only when Flutter supplies a session ID.
    if result.session_id is not None:
        save_cognitive_session(
            session_id=result.session_id,
            accuracy=result.accuracy,
            response_time=result.response_time,
            difficulty=result.difficulty,
            baseline_time=result.baseline_time,
            cognitive_score=evaluation["cognitive_score"],
            next_difficulty=evaluation["next_difficulty"],
        )

    return evaluation

@app.get("/cognitive-history")
def get_cognitive_history():
    from database.db import get_connection

    with get_connection() as connection:
        rows = connection.execute(
            """
            SELECT
                session_id,
                accuracy,
                response_time,
                difficulty,
                cognitive_score,
                next_difficulty,
                created_at
            FROM cognitive_sessions
            ORDER BY id DESC
            LIMIT 100
            """
        ).fetchall()

    return {
        "sessions": [dict(row) for row in rows]
    }


class NonLinearCurvesRequest(BaseModel):
    scores: list[float] = Field(default_factory=list)
    median_rts: list[float] = Field(default_factory=list)
    accuracies: list[float] = Field(default_factory=list)


@app.post("/analytics/non-linear-curves")
def non_linear_curves(payload: NonLinearCurvesRequest):
    return analyze_session_curves(
        scores=payload.scores,
        median_rts=payload.median_rts,
        accuracies=payload.accuracies,
    )


@app.get("/analytics/model-metrics")
def get_model_metrics():
    import json
    if not BENCHMARKS_PATH.exists():
        raise HTTPException(status_code=404, detail="Model benchmarks not trained yet.")
    with open(BENCHMARKS_PATH, "r", encoding="utf-8") as f:
        return json.load(f)


class RAGQuery(BaseModel):
    question: str
    history: list[dict[str, str]] | None = None


@app.post("/rag/query")
def rag_query(request: RAGQuery):
    question = request.question.strip()

    if not question:
        raise HTTPException(
            status_code=400,
            detail="Question cannot be empty."
        )

    if len(question) > 1000:
        raise HTTPException(
            status_code=400,
            detail="Question is too long."
        )

    try:
        result = answer_question(question, history=request.history)
        return result

    except Exception as error:
        print(f"RAG error: {error}")
        err_str = str(error)
        if "GEMINI_API_KEY" in err_str:
            detail_msg = "GEMINI_API_KEY is missing. Please set it in PowerShell ($env:GEMINI_API_KEY='your-key') or in backend/.env"
        elif "API_KEY_INVALID" in err_str or "API key not valid" in err_str:
            detail_msg = "The configured GEMINI_API_KEY is invalid. Please check your key from Google AI Studio."
        else:
            detail_msg = f"Research assistant error: {err_str}"
        raise HTTPException(
            status_code=503,
            detail=detail_msg
        )
