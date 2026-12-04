import json
import sys
import unittest
from pathlib import Path

BACKEND_DIR = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(BACKEND_DIR))

from fastapi.testclient import TestClient
from main import app
from ml.cognitive_score import calculate_cognitive_score
from ml.adaptive_difficulty import adjust_difficulty_with_details
from ml.game_performance import evaluate_game
from ml.nonlinear_analytics import (
    analyze_session_curves,
    fit_exponential_rt_decay,
    fit_quadratic_learning_curve,
)
from ml.train_models import BENCHMARKS_PATH, engineer_features
from rag.retriever import retrieve


class TestMlAndNonlinearEngine(unittest.TestCase):
    def test_cognitive_score_weights_and_bounds(self):
        score = calculate_cognitive_score(95, 0.8, "Easy", 1.0)
        self.assertGreaterEqual(score, 0)
        self.assertLessEqual(score, 100)
        self.assertEqual(score, 89.5)

        with self.assertRaises(ValueError):
            calculate_cognitive_score(110, 0.8, "Easy", 1.0)
        with self.assertRaises(ValueError):
            calculate_cognitive_score(80, -0.5, "Medium", 1.0)
        with self.assertRaises(ValueError):
            calculate_cognitive_score(80, 0.8, "Expert", 1.0)

    def test_feature_engineering_vector_shape(self):
        feats = engineer_features(88.0, 0.72, "Medium", 1.0)
        self.assertEqual(feats.shape, (14,))
        self.assertFalse(any(abs(v) > 1e6 for v in feats))

    def test_adaptive_difficulty_ml_inference(self):
        up = adjust_difficulty_with_details(96.0, 0.65, "Easy", 1.0)
        self.assertEqual(up["next_difficulty"], "Medium")
        self.assertIn("StackingEnsemble", up["ml_model_used"])
        self.assertGreater(up["confidence"], 0.6)

        down = adjust_difficulty_with_details(45.0, 1.95, "Hard", 1.0)
        self.assertEqual(down["next_difficulty"], "Medium")

        hold = adjust_difficulty_with_details(76.0, 1.08, "Medium", 1.0)
        self.assertEqual(hold["next_difficulty"], "Medium")

    def test_exponential_rt_decay_fit_accuracy(self):
        # Synthetic clean exponential curve: RT(n) = 400 + 380 * exp(-0.3 * n)
        import math

        rts = [400 + 380 * math.exp(-0.3 * i) for i in range(10)]
        res = fit_exponential_rt_decay(rts)
        self.assertEqual(res["model"], "exponential_decay")
        self.assertGreaterEqual(res["r_squared"], 0.95)
        self.assertEqual(len(res["curve_points"]), 25)
        self.assertEqual(len(res["forecast_points"]), 3)

    def test_quadratic_learning_curve_fit(self):
        scores = [52.0, 61.0, 69.0, 75.0, 81.0, 86.0, 89.0, 91.0]
        res = fit_quadratic_learning_curve(scores)
        self.assertEqual(res["model"], "quadratic_polynomial")
        self.assertGreaterEqual(res["r_squared"], 0.95)
        self.assertEqual(len(res["curve_points"]), 25)
        self.assertEqual(len(res["forecast_points"]), 3)

    def test_combined_nonlinear_bundle(self):
        bundle = analyze_session_curves(
            scores=[54, 62, 70, 77, 83, 88],
            median_rts=[780, 690, 615, 560, 515, 485],
            accuracies=[66, 74, 80, 85, 90, 93],
        )
        self.assertIn("rt_decay", bundle)
        self.assertIn("score_learning", bundle)
        self.assertIn("speed_accuracy_tradeoff", bundle)
        self.assertGreater(bundle["speed_accuracy_tradeoff"]["flow_ratio"], 0.4)

    def test_ml_benchmarks_cross_validation_threshold(self):
        self.assertTrue(BENCHMARKS_PATH.exists(), "ML benchmark artifact missing")
        with open(BENCHMARKS_PATH, "r", encoding="utf-8") as f:
            data = json.load(f)
        stacking = next(m for m in data["models"] if "Stacking" in m["model_name"])
        self.assertGreaterEqual(stacking["cv_accuracy_mean"], 95.0)
        self.assertGreaterEqual(stacking["roc_auc"], 98.0)


class TestFastApiEndpoints(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.client = TestClient(app)

    def test_health_and_root_endpoints(self):
        res_root = self.client.get("/")
        self.assertEqual(res_root.status_code, 200)
        body = res_root.json()
        self.assertIn("Cogni Backend", body["message"])

        res_health = self.client.get("/health")
        self.assertEqual(res_health.status_code, 200)
        self.assertEqual(res_health.json()["status"], "ok")

    def test_evaluate_game_and_persistence(self):
        payload = {
            "accuracy": 92.5,
            "response_time": 0.74,
            "difficulty": "Easy",
            "baseline_time": 1.0,
            "session_id": "unit_test_session_001",
        }
        res = self.client.post("/evaluate-game", json=payload)
        self.assertEqual(res.status_code, 200)
        data = res.json()
        self.assertEqual(data["next_difficulty"], "Medium")
        self.assertIn("cognitive_score", data)
        self.assertIn("cognitive_zone", data)

        # Invalid payload checks
        bad = self.client.post(
            "/evaluate-game",
            json={"accuracy": 140, "response_time": 1.0, "difficulty": "Easy", "baseline_time": 1.0},
        )
        self.assertEqual(bad.status_code, 422)

    def test_analytics_endpoints(self):
        res_metrics = self.client.get("/analytics/model-metrics")
        self.assertEqual(res_metrics.status_code, 200)
        self.assertGreaterEqual(len(res_metrics.json()["models"]), 5)

        res_curves = self.client.post(
            "/analytics/non-linear-curves",
            json={
                "scores": [50, 62, 73, 81, 87],
                "median_rts": [790, 680, 595, 535, 490],
                "accuracies": [64, 73, 81, 88, 92],
            },
        )
        self.assertEqual(res_curves.status_code, 200)
        self.assertIn("rt_decay", res_curves.json())
        self.assertIn("score_learning", res_curves.json())

    def test_rag_input_validation_and_retrieval_recency(self):
        empty_res = self.client.post("/rag/query", json={"question": "   "})
        self.assertEqual(empty_res.status_code, 400)

        long_res = self.client.post("/rag/query", json={"question": "a" * 1005})
        self.assertEqual(long_res.status_code, 400)

        # Verify hybrid retrieval pulls recent 2023-2026 articles & cogni specs
        retrieved = retrieve("adaptive difficulty machine learning cognitive training", top_k=6)
        metas = retrieved["metadatas"][0]
        self.assertEqual(len(metas), 6)
        years = [int(str(m.get("year", "2000"))[:4]) for m in metas if str(m.get("year", ""))[:4].isdigit()]
        self.assertTrue(any(y >= 2024 for y in years), f"Expected >=2024 studies in {years}")


if __name__ == "__main__":
    suite = unittest.defaultTestLoader.loadTestsFromModule(sys.modules[__name__])
    runner = unittest.TextTestRunner(verbosity=2)
    result = runner.run(suite)
    sys.exit(0 if result.wasSuccessful() else 1)
