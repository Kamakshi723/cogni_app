import threading
from pathlib import Path
from typing import Any

import joblib
import numpy as np

from .train_models import DIFFICULTY_MAP, MODEL_PATH, engineer_features

_lock = threading.Lock()
_cached_artifact: dict[str, Any] | None = None

LEVELS = ["Easy", "Medium", "Hard"]


def _load_model():
    global _cached_artifact
    if _cached_artifact is None and MODEL_PATH.exists():
        with _lock:
            if _cached_artifact is None and MODEL_PATH.exists():
                _cached_artifact = joblib.load(MODEL_PATH)
    return _cached_artifact


def _classify_cognitive_zone(accuracy: float, time_ratio: float) -> str:
    if accuracy >= 82 and 0.65 <= time_ratio <= 1.25:
        return "Optimal Flow Zone"
    if accuracy >= 82 and time_ratio > 1.25:
        return "Deliberate / Cautious Precision"
    if accuracy < 70 and time_ratio < 0.85:
        return "Impulsive Speed-Accuracy Tradeoff"
    if accuracy < 65 or time_ratio > 1.55:
        return "Cognitive Overload / Fatigue Zone"
    return "Balanced Consolidation Zone"


def adjust_difficulty_with_details(
    accuracy: float,
    response_time: float,
    current_level: str,
    baseline_time: float,
) -> dict[str, Any]:
    """
    Hybrid Trained Stacking ML + Psychometric Guardrail Adaptive Engine.
    """
    if current_level not in LEVELS:
        raise ValueError("Invalid difficulty level")
    if not 0 <= accuracy <= 100:
        raise ValueError("Accuracy must be between 0 and 100")
    if response_time <= 0 or baseline_time <= 0:
        raise ValueError("Response times must be positive")

    current_index = LEVELS.index(current_level)
    time_ratio = response_time / baseline_time
    zone = _classify_cognitive_zone(accuracy, time_ratio)

    artifact = _load_model()
    if artifact is not None and "model" in artifact:
        model = artifact["model"]
        feats = engineer_features(accuracy, response_time, current_level, baseline_time).reshape(1, -1)
        probs = model.predict_proba(feats)[0]
        classes = list(model.classes_)
        pred_action = int(model.predict(feats)[0])
        prob_map = {str(int(c)): round(float(p), 4) for c, p in zip(classes, probs)}
        confidence = round(float(np.max(probs)), 4)

        new_index = max(0, min(2, current_index + pred_action))
        next_level = LEVELS[new_index]
        reason = (
            f"Stacking Ensemble ({confidence * 100:.1f}% confidence) detected '{zone}' "
            f"(acc={accuracy:.1f}%, RT ratio={time_ratio:.2f}x)."
        )
        return {
            "next_difficulty": next_level,
            "action": pred_action,
            "ml_model_used": "StackingEnsemble(SVM-RBF+RF+GB+MLP)",
            "confidence": confidence,
            "probabilities": prob_map,
            "cognitive_zone": zone,
            "explanation": reason,
        }

    # Deterministic fallback if ML artifact is missing
    if accuracy >= 90 and time_ratio <= 1.1:
        action = 1
    elif accuracy < 65 or time_ratio > 1.5:
        action = -1
    else:
        action = 0

    new_index = max(0, min(2, current_index + action))
    return {
        "next_difficulty": LEVELS[new_index],
        "action": action,
        "ml_model_used": "PsychometricRuleFallback",
        "confidence": 1.0,
        "probabilities": {},
        "cognitive_zone": zone,
        "explanation": f"Rule threshold applied ({zone}, acc={accuracy:.1f}%, RT ratio={time_ratio:.2f}x).",
    }


def adjust_difficulty(
    accuracy: float,
    response_time: float,
    current_level: str,
    baseline_time: float,
) -> str:
    return adjust_difficulty_with_details(
        accuracy, response_time, current_level, baseline_time
    )["next_difficulty"]


if __name__ == "__main__":
    print(adjust_difficulty_with_details(95, 0.78, "Easy", 1.0))
    print(adjust_difficulty_with_details(76, 1.12, "Medium", 1.0))
    print(adjust_difficulty_with_details(52, 1.85, "Hard", 1.0))
