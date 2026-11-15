def adjust_difficulty(
    accuracy,
    response_time,
    current_level,
    baseline_time
):
    """
    Rule-based adaptive difficulty prototype.

    accuracy: percentage (0-100)
    response_time: average response time in seconds
    current_level: Easy, Medium, or Hard
    baseline_time: expected time for this specific game
    """

    levels = ["Easy", "Medium", "Hard"]

    if current_level not in levels:
        raise ValueError("Invalid difficulty level")

    if not 0 <= accuracy <= 100:
        raise ValueError("Accuracy must be between 0 and 100")

    if response_time <= 0 or baseline_time <= 0:
        raise ValueError("Response times must be positive")

    current_index = levels.index(current_level)

    # Compare response time to the game-specific baseline
    time_ratio = response_time / baseline_time

    # Strong performance: increase difficulty
    if accuracy >= 90 and time_ratio <= 1.1:
        new_index = min(current_index + 1, 2)

    # Poor performance: decrease difficulty
    elif accuracy < 65 or time_ratio > 1.5:
        new_index = max(current_index - 1, 0)

    # Otherwise maintain difficulty
    else:
        new_index = current_index

    return levels[new_index]


# Test the algorithm
if __name__ == "__main__":
    print(adjust_difficulty(95, 0.8, "Easy", 1.0))
    print(adjust_difficulty(75, 1.1, "Medium", 1.0))
    print(adjust_difficulty(50, 1.8, "Hard", 1.0))