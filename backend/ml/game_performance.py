from .adaptive_difficulty import adjust_difficulty_with_details
from .cognitive_score import calculate_cognitive_score


def evaluate_game(accuracy, response_time, difficulty, baseline_time):
    score = calculate_cognitive_score(
        accuracy, response_time, difficulty, baseline_time
    )

    adaptation = adjust_difficulty_with_details(
        accuracy, response_time, difficulty, baseline_time
    )

    return {
        "cognitive_score": score,
        "current_difficulty": difficulty,
        "next_difficulty": adaptation["next_difficulty"],
        "action": adaptation["action"],
        "ml_model_used": adaptation["ml_model_used"],
        "confidence": adaptation["confidence"],
        "probabilities": adaptation["probabilities"],
        "cognitive_zone": adaptation["cognitive_zone"],
        "explanation": adaptation["explanation"],
    }


if __name__ == "__main__":
    result = evaluate_game(
        accuracy=95,
        response_time=0.8,
        difficulty="Easy",
        baseline_time=1.0,
    )
    print(result)
