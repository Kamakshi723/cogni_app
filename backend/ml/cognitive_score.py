def calculate_cognitive_score(
    accuracy,
    response_time,
    difficulty,
    baseline_time
):
    """
    Calculate an app-specific Cogni performance score (0-100).

    accuracy: percentage from 0 to 100
    response_time: average response time in seconds
    difficulty: Easy, Medium, or Hard
    baseline_time: expected response time for this game
    """

    if not 0 <= accuracy <= 100:
        raise ValueError("Accuracy must be between 0 and 100")

    if response_time <= 0 or baseline_time <= 0:
        raise ValueError("Response times must be positive")

    difficulty_weights = {
        "Easy": 0.5,
        "Medium": 0.75,
        "Hard": 1.0
    }

    if difficulty not in difficulty_weights:
        raise ValueError("Invalid difficulty")

    # 1. Accuracy score
    accuracy_score = accuracy

    # 2. Speed score (maximum 100)
    speed_score = min(
        100,
        (baseline_time / response_time) * 100
    )

    # 3. Difficulty score
    difficulty_score = difficulty_weights[difficulty] * 100

    # Weighted final score
    final_score = (
        0.60 * accuracy_score +
        0.25 * speed_score +
        0.15 * difficulty_score
    )

    return round(final_score, 2)


# Test the scoring function
if __name__ == "__main__":
    print(calculate_cognitive_score(95, 0.8, "Easy", 1.0))
    print(calculate_cognitive_score(75, 1.1, "Medium", 1.0))
    print(calculate_cognitive_score(50, 1.8, "Hard", 1.0))