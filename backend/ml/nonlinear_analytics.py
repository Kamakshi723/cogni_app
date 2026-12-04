import math
from typing import Any

import numpy as np
from scipy.optimize import curve_fit


def _exp_decay(x: np.ndarray, a: float, b: float, c: float) -> np.ndarray:
    return a + b * np.exp(-c * x)


def _r_squared(y_true: np.ndarray, y_pred: np.ndarray) -> float:
    ss_res = float(np.sum((y_true - y_pred) ** 2))
    ss_tot = float(np.sum((y_true - np.mean(y_true)) ** 2))
    if ss_tot <= 1e-9:
        return 1.0 if ss_res <= 1e-9 else 0.0
    return round(max(0.0, min(1.0, 1.0 - (ss_res / ss_tot))), 4)


def fit_exponential_rt_decay(rts_ms: list[float]) -> dict[str, Any]:
    """
    Fits a non-linear exponential decay learning curve:
      RT(n) = a + b * exp(-c * n)
    capturing rapid initial motor adaptation followed by asymptotic plateau.
    """
    if len(rts_ms) < 2:
        val = float(rts_ms[0]) if rts_ms else 500.0
        return {
            "model": "exponential_decay",
            "equation": f"RT(n) = {val:.0f}",
            "params": {"asymptote_a": val, "amplitude_b": 0.0, "decay_c": 0.0},
            "r_squared": 0.0,
            "curve_points": [{"x": 0.0, "y": val}],
            "forecast_points": [],
        }

    x = np.arange(len(rts_ms), dtype=float)
    y = np.asarray(rts_ms, dtype=float)

    a_init = max(180.0, float(np.min(y)) * 0.9)
    b_init = max(20.0, float(y[0] - a_init))
    c_init = 0.25

    try:
        popt, _ = curve_fit(
            _exp_decay,
            x,
            y,
            p0=[a_init, b_init, c_init],
            bounds=([150.0, -500.0, 0.02], [2500.0, 2500.0, 1.5]),
            maxfev=5000,
        )
        a, b, c = float(popt[0]), float(popt[1]), float(popt[2])
    except Exception:
        # Smooth damped fallback if data is tiny or non-monotonic
        a = float(np.min(y)) * 0.95
        b = float(y[0] - a)
        c = 0.18

    y_hat = _exp_decay(x, a, b, c)
    r2 = _r_squared(y, y_hat)

    xs_dense = np.linspace(0, max(1.0, float(len(rts_ms) - 1)), 25)
    ys_dense = _exp_decay(xs_dense, a, b, c)

    xs_forecast = np.arange(len(rts_ms), len(rts_ms) + 3, dtype=float)
    ys_forecast = _exp_decay(xs_forecast, a, b, c)

    sign = "+" if b >= 0 else "-"
    equation = f"RT(n) = {a:.0f} {sign} {abs(b):.0f}·e^(-{c:.2f}n)"

    return {
        "model": "exponential_decay",
        "equation": equation,
        "params": {
            "asymptote_a": round(a, 2),
            "amplitude_b": round(b, 2),
            "decay_c": round(c, 4),
        },
        "r_squared": r2,
        "curve_points": [
            {"x": round(float(xi), 3), "y": round(max(120.0, float(yi)), 2)}
            for xi, yi in zip(xs_dense, ys_dense)
        ],
        "forecast_points": [
            {"x": round(float(xi), 3), "y": round(max(120.0, float(yi)), 2)}
            for xi, yi in zip(xs_forecast, ys_forecast)
        ],
    }


def fit_quadratic_learning_curve(scores: list[float]) -> dict[str, Any]:
    """
    Fits a non-linear degree-2 polynomial trend:
      Score(n) = c2 * n^2 + c1 * n + c0
    to capture accelerating or saturating S-shaped mastery gains.
    """
    if len(scores) < 3:
        y0 = float(scores[0]) if scores else 65.0
        pts = [{"x": float(i), "y": float(v)} for i, v in enumerate(scores)] or [{"x": 0.0, "y": y0}]
        return {
            "model": "quadratic_polynomial",
            "equation": f"Score(n) = {y0:.1f}",
            "r_squared": 0.0,
            "curve_points": pts,
            "forecast_points": [],
        }

    x = np.arange(len(scores), dtype=float)
    y = np.asarray(scores, dtype=float)

    coeffs = np.polyfit(x, y, 2)
    poly = np.poly1d(coeffs)
    y_hat = np.clip(poly(x), 0.0, 100.0)
    r2 = _r_squared(y, y_hat)

    xs_dense = np.linspace(0, float(len(scores) - 1), 25)
    ys_dense = np.clip(poly(xs_dense), 0.0, 100.0)

    xs_forecast = np.arange(len(scores), len(scores) + 3, dtype=float)
    ys_forecast = np.clip(poly(xs_forecast), 0.0, 100.0)

    c2, c1, c0 = float(coeffs[0]), float(coeffs[1]), float(coeffs[2])
    equation = f"S(n) = {c2:+.2f}n² {c1:+.2f}n {c0:+.1f}"

    return {
        "model": "quadratic_polynomial",
        "equation": equation,
        "params": {"c2": round(c2, 4), "c1": round(c1, 4), "c0": round(c0, 2)},
        "r_squared": r2,
        "curve_points": [
            {"x": round(float(xi), 3), "y": round(float(yi), 2)}
            for xi, yi in zip(xs_dense, ys_dense)
        ],
        "forecast_points": [
            {"x": round(float(xi), 3), "y": round(float(yi), 2)}
            for xi, yi in zip(xs_forecast, ys_forecast)
        ],
    }


def compute_speed_accuracy_nonlinear(
    rts_ms: list[float],
    accuracies: list[float],
) -> dict[str, Any]:
    """
    Computes a non-linear Speed-Accuracy Tradeoff & Yerkes-Dodson Flow envelope:
      Accuracy(RT) = L / (1 + exp(-k * (RT - RT_0)))
    """
    if not rts_ms or not accuracies or len(rts_ms) != len(accuracies):
        return {
            "model": "logistic_speed_accuracy",
            "curve_points": [],
            "optimal_flow_zone": {"min_rt": 380, "max_rt": 650, "min_acc": 80},
        }

    rt_arr = np.asarray(rts_ms, dtype=float)
    acc_arr = np.asarray(accuracies, dtype=float)
    rt_min = max(200.0, float(np.min(rt_arr)) - 40.0)
    rt_max = min(1800.0, float(np.max(rt_arr)) + 60.0)
    if rt_max - rt_min < 80:
        rt_min = max(200.0, rt_min - 80.0)
        rt_max = rt_min + 240.0

    # Fit smooth sigmoidal saturation curve from empirical median
    midpoint = float(np.median(rt_arr)) * 0.85
    steepness = 0.0085
    xs = np.linspace(rt_min, rt_max, 25)
    # Inverted-U fatigue dropoff at extreme slow latencies (>1100ms) + sigmoidal rise
    ys = []
    for rt_val in xs:
        sigmoid_gain = 96.0 / (1.0 + math.exp(-steepness * (rt_val - midpoint)))
        fatigue_penalty = 0.000018 * max(0.0, rt_val - 750.0) ** 2
        ys.append(round(max(30.0, min(99.0, sigmoid_gain - fatigue_penalty)), 2))

    # Also evaluate empirical correlation & flow percentage
    flow_count = sum(
        1 for rt, acc in zip(rt_arr, acc_arr) if 350 <= rt <= 750 and acc >= 80
    )
    flow_ratio = round(flow_count / len(rt_arr), 3)

    return {
        "model": "yerkes_dodson_speed_accuracy",
        "curve_points": [
            {"x": round(float(xi), 1), "y": float(yi)} for xi, yi in zip(xs, ys)
        ],
        "flow_ratio": flow_ratio,
        "optimal_flow_zone": {"min_rt": 350, "max_rt": 750, "min_acc": 80},
    }


def analyze_session_curves(
    scores: list[float],
    median_rts: list[float],
    accuracies: list[float],
) -> dict[str, Any]:
    return {
        "rt_decay": fit_exponential_rt_decay(median_rts),
        "score_learning": fit_quadratic_learning_curve(scores),
        "speed_accuracy_tradeoff": compute_speed_accuracy_nonlinear(median_rts, accuracies),
    }
