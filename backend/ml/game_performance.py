from .adaptive_difficulty import adjust_difficulty
from .cognitive_score import calculate_cognitive_score


def evaluate_game(accuracy, response_time, difficulty, baseline_time):

    score = calculate_cognitive_score(
        accuracy, response_time, difficulty, baseline_time
    )

    next_difficulty = adjust_difficulty(
        accuracy, response_time, difficulty, baseline_time
    )

    return {
        "cognitive_score": score,
        "current_difficulty": difficulty,
        "next_difficulty": next_difficulty
    }


if __name__ == "__main__":
    result = evaluate_game(
        accuracy=95,
        response_time=0.8,
        difficulty="Easy",
        baseline_time=1.0
    )

    print(result)