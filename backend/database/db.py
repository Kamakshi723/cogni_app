
import sqlite3
from pathlib import Path

DATABASE_PATH = Path(__file__).resolve().parent / "cogni.db"


def get_connection():
    connection = sqlite3.connect(DATABASE_PATH)
    connection.row_factory = sqlite3.Row
    return connection


def initialize_database():
    with get_connection() as connection:
        connection.execute("""
            CREATE TABLE IF NOT EXISTS cognitive_sessions (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                session_id TEXT NOT NULL UNIQUE,
                accuracy REAL NOT NULL,
                response_time REAL NOT NULL,
                difficulty TEXT NOT NULL,
                baseline_time REAL NOT NULL,
                cognitive_score REAL NOT NULL,
                next_difficulty TEXT NOT NULL,
                created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
            )
        """)
        connection.commit()

def save_cognitive_session(
    session_id: str,
    accuracy: float,
    response_time: float,
    difficulty: str,
    baseline_time: float,
    cognitive_score: float,
    next_difficulty: str,
):
    with get_connection() as connection:
        connection.execute(
            """
            INSERT INTO cognitive_sessions (
                session_id,
                accuracy,
                response_time,
                difficulty,
                baseline_time,
                cognitive_score,
                next_difficulty
            )
            VALUES (?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(session_id) DO NOTHING
            """,
            (
                session_id,
                accuracy,
                response_time,
                difficulty,
                baseline_time,
                cognitive_score,
                next_difficulty,
            ),
        )
        connection.commit()
