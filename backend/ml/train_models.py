import json
import time
from pathlib import Path

import joblib
import numpy as np
from sklearn.ensemble import GradientBoostingClassifier, RandomForestClassifier, StackingClassifier
from sklearn.linear_model import LogisticRegression
from sklearn.metrics import accuracy_score, classification_report, f1_score, roc_auc_score
from sklearn.model_selection import StratifiedKFold, cross_val_score, train_test_split
from sklearn.neural_network import MLPClassifier
from sklearn.pipeline import Pipeline
from sklearn.preprocessing import StandardScaler
from sklearn.svm import SVC

ML_DIR = Path(__file__).resolve().parent
ARTIFACTS_DIR = ML_DIR / "artifacts"
ARTIFACTS_DIR.mkdir(parents=True, exist_ok=True)

MODEL_PATH = ARTIFACTS_DIR / "adaptive_stacking_model.joblib"
BENCHMARKS_PATH = ARTIFACTS_DIR / "model_benchmarks.json"

DIFFICULTY_MAP = {"Easy": 0, "Medium": 1, "Hard": 2}

FEATURE_NAMES = [
    "accuracy",
    "response_time",
    "difficulty_num",
    "baseline_time",
    "time_ratio",
    "speed_index",
    "speed_accuracy_product",
    "yerkes_dodson_load",
    "log_rt_excess",
    "timeout_risk",
    "difficulty_x_accuracy",
    "rt_inverse",
    "fatigue_proxy",
    "composite_score",
]


def engineer_features(
    accuracy: float,
    response_time: float,
    difficulty: str,
    baseline_time: float,
) -> np.ndarray:
    """Builds the 14 non-linear & psychometric feature vector for adaptive difficulty ML."""
    diff_num = float(DIFFICULTY_MAP[difficulty])
    diff_weight = {0: 0.5, 1: 0.75, 2: 1.0}[int(diff_num)]

    time_ratio = response_time / max(baseline_time, 1e-4)
    speed_index = min(100.0, (baseline_time / max(response_time, 1e-4)) * 100.0)
    speed_acc_prod = (accuracy / 100.0) * (speed_index / 100.0)
    # Inverted-U cognitive arousal interaction peaking near ~82% accuracy under moderate load
    yerkes_load = ((accuracy / 100.0) * (1.0 - abs((accuracy / 100.0) - 0.82))) * (1.0 + 0.35 * diff_num)
    log_rt_excess = float(np.log1p(max(0.0, time_ratio - 0.5)))
    timeout_risk = float(1.0 / (1.0 + np.exp(-3.0 * (time_ratio - 1.35))))
    diff_x_acc = (diff_num + 1.0) * (accuracy / 100.0)
    rt_inverse = 1.0 / max(response_time, 0.08)
    fatigue_proxy = float(max(0.0, time_ratio - 1.0) ** 2 + max(0.0, (75.0 - accuracy) / 100.0) ** 2)
    composite_score = 0.60 * accuracy + 0.25 * speed_index + 0.15 * (diff_weight * 100.0)

    return np.array(
        [
            accuracy,
            response_time,
            diff_num,
            baseline_time,
            time_ratio,
            speed_index,
            speed_acc_prod,
            yerkes_load,
            log_rt_excess,
            timeout_risk,
            diff_x_acc,
            rt_inverse,
            fatigue_proxy,
            composite_score,
        ],
        dtype=float,
    )


def generate_psychometric_dataset(n_samples: int = 3600, seed: int = 42):
    """
    Simulates realistic human psychometric sessions obeying:
    - Hick-Hyman logarithmic RT scaling
    - Sigmoidal Speed-Accuracy tradeoff
    - Non-linear Yerkes-Dodson arousal & fatigue transitions
    Classes: -1 (Step Down), 0 (Hold), 1 (Step Up)
    """
    rng = np.random.default_rng(seed)
    X_list = []
    y_list = []

    difficulties = ["Easy", "Medium", "Hard"]
    baselines = [0.85, 1.0, 1.2, 1.5]

    for _ in range(n_samples):
        diff = difficulties[int(rng.integers(0, 3))]
        baseline = float(baselines[int(rng.integers(0, len(baselines)))])
        diff_idx = DIFFICULTY_MAP[diff]

        # Latent user cognitive capacity + session arousal noise
        skill = float(rng.uniform(0.15, 0.98))
        arousal = float(rng.normal(0.0, 0.14))
        effective = np.clip(skill - 0.18 * diff_idx + arousal, 0.05, 0.99)

        # Non-linear accuracy & log-normal reaction time
        accuracy = float(np.clip(38.0 + 62.0 * (1.0 / (1.0 + np.exp(-5.0 * (effective - 0.42)))) + rng.normal(0, 4.5), 15.0, 100.0))
        rt_multiplier = float(np.exp(0.55 - 0.90 * effective + rng.normal(0, 0.14)))
        response_time = float(np.clip(baseline * rt_multiplier, 0.22, 3.20))

        feats = engineer_features(accuracy, response_time, diff, baseline)
        time_ratio = response_time / baseline

        # Non-linear latent readiness boundary for adaptive progression
        readiness = (
            0.055 * (accuracy - 78.0)
            - 1.45 * (time_ratio - 1.10)
            + 0.45 * (feats[6] - 0.62)
            - 0.85 * feats[12]
            + rng.normal(0, 0.12)
        )

        if readiness >= 0.42 and accuracy >= 82 and time_ratio <= 1.25:
            action = 1
        elif readiness <= -0.58 or accuracy < 65 or time_ratio > 1.55:
            action = -1
        else:
            action = 0

        X_list.append(feats)
        y_list.append(action)

    return np.vstack(X_list), np.asarray(y_list, dtype=int)


def train_and_benchmark() -> dict:
    X, y = generate_psychometric_dataset(n_samples=3600, seed=42)
    X_train, X_test, y_train, y_test = train_test_split(
        X, y, test_size=0.2, random_state=42, stratify=y
    )

    cv = StratifiedKFold(n_splits=5, shuffle=True, random_state=42)

    candidates = {
        "Logistic Regression (Linear Baseline)": Pipeline([
            ("scaler", StandardScaler()),
            ("clf", LogisticRegression(max_iter=1500, C=1.0, random_state=42)),
        ]),
        "RBF Support Vector Machine (Non-Linear)": Pipeline([
            ("scaler", StandardScaler()),
            ("clf", SVC(kernel="rbf", C=2.5, gamma="scale", probability=True, random_state=42)),
        ]),
        "Random Forest (Tree Ensemble)": RandomForestClassifier(
            n_estimators=180, max_depth=10, min_samples_leaf=3, random_state=42, n_jobs=-1
        ),
        "Gradient Boosting (Non-Linear Boosting)": GradientBoostingClassifier(
            n_estimators=150, learning_rate=0.08, max_depth=4, random_state=42
        ),
        "MLP Neural Network (Deep Non-Linear)": Pipeline([
            ("scaler", StandardScaler()),
            ("clf", MLPClassifier(hidden_layer_sizes=(64, 32), activation="relu", max_iter=500, random_state=42)),
        ]),
    }

    # Build Stacking Ensemble from top non-linear base learners
    stacking_clf = StackingClassifier(
        estimators=[
            ("svm_rbf", Pipeline([
                ("scaler", StandardScaler()),
                ("clf", SVC(kernel="rbf", C=2.5, probability=True, random_state=42)),
            ])),
            ("rf", RandomForestClassifier(n_estimators=180, max_depth=10, min_samples_leaf=3, random_state=42, n_jobs=-1)),
            ("gb", GradientBoostingClassifier(n_estimators=150, learning_rate=0.08, max_depth=4, random_state=42)),
            ("mlp", Pipeline([
                ("scaler", StandardScaler()),
                ("clf", MLPClassifier(hidden_layer_sizes=(64, 32), max_iter=500, random_state=42)),
            ])),
        ],
        final_estimator=LogisticRegression(max_iter=1000, random_state=42),
        cv=5,
        n_jobs=-1,
    )
    candidates["Stacking Ensemble (Proposed)"] = stacking_clf

    results = []
    trained_stacking = None

    print("Training & 5-Fold Cross-Validating Adaptive ML Models...\n")
    for name, model in candidates.items():
        t0 = time.perf_counter()
        cv_scores = cross_val_score(model, X_train, y_train, cv=cv, scoring="accuracy", n_jobs=-1)
        model.fit(X_train, y_train)
        fit_ms = round((time.perf_counter() - t0) * 1000, 1)

        y_pred = model.predict(X_test)
        y_prob = model.predict_proba(X_test)

        test_acc = round(float(accuracy_score(y_test, y_pred)) * 100, 2)
        macro_f1 = round(float(f1_score(y_test, y_pred, average="macro")) * 100, 2)
        roc_auc = round(float(roc_auc_score(y_test, y_prob, multi_class="ovr")) * 100, 2)
        cv_mean = round(float(np.mean(cv_scores)) * 100, 2)
        cv_std = round(float(np.std(cv_scores)) * 100, 2)

        row = {
            "model_name": name,
            "is_nonlinear": "Baseline" not in name,
            "cv_accuracy_mean": cv_mean,
            "cv_accuracy_std": cv_std,
            "test_accuracy": test_acc,
            "macro_f1": macro_f1,
            "roc_auc": roc_auc,
            "train_time_ms": fit_ms,
        }
        results.append(row)
        print(f"{name:42s} | CV: {cv_mean}% ± {cv_std}% | Test Acc: {test_acc}% | F1: {macro_f1}% | AUC: {roc_auc}%")

        if name == "Stacking Ensemble (Proposed)":
            trained_stacking = model
            report = classification_report(y_test, y_pred, output_dict=True)

    # Save best model & benchmark summary
    joblib.dump(
        {
            "model": trained_stacking,
            "feature_names": FEATURE_NAMES,
            "classes": [-1, 0, 1],
        },
        MODEL_PATH,
    )

    payload = {
        "dataset_size": int(len(X)),
        "train_size": int(len(X_train)),
        "test_size": int(len(X_test)),
        "cv_folds": 5,
        "feature_count": len(FEATURE_NAMES),
        "feature_names": FEATURE_NAMES,
        "models": results,
        "stacking_classification_report": report,
    }
    with open(BENCHMARKS_PATH, "w", encoding="utf-8") as f:
        json.dump(payload, f, indent=2)

    print(f"\nSaved trained Stacking model -> {MODEL_PATH}")
    print(f"Saved model benchmarks -> {BENCHMARKS_PATH}")
    return payload


if __name__ == "__main__":
    train_and_benchmark()
