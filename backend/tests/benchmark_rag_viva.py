import sys
import time
from pathlib import Path

BACKEND_DIR = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(BACKEND_DIR))

from rag.rag_pipeline import answer_question

PANEL_QUESTIONS = [
    ("Neuroscience", "Why does the Stroop effect increase reaction time in incongruent trials?"),
    ("Recent 2024-2026 Evidence", "What do recent 2024 to 2026 studies show about adaptive difficulty in computerized cognitive training?"),
    ("ML & Non-Linear Curves", "Why does reaction time follow an exponential or non-linear decay curve during training?"),
    ("System Architecture", "How does Cogni combine ChromaDB, Gemini, and Stacking ML models safely?"),
    ("Clinical & Panel Edge Question", "Can playing mobile cognitive games diagnose ADHD or dementia, or predict IQ?"),
]


def run_benchmark():
    print("=" * 72)
    print("COGNI HYBRID RAG PANEL EVALUATION BENCHMARK")
    print("=" * 72)
    passed = 0

    for category, question in PANEL_QUESTIONS:
        t0 = time.perf_counter()
        res = answer_question(question)
        elapsed = round(time.perf_counter() - t0, 2)
        ans = res.get("answer", "")
        sources = res.get("sources", [])
        has_citation = "[1]" in ans or "[2]" in ans or "[3]" in ans
        years = [s["title"] for s in sources]
        ok = len(ans) > 120 and len(sources) >= 3 and has_citation
        if ok:
            passed += 1

        print(f"\n[{category}] ({elapsed}s) -> {'PASS' if ok else 'CHECK'}")
        print(f"Q: {question}")
        print(f"Sources ({len(sources)}): {years[:3]}")
        print(f"Answer snippet: {ans[:220].replace(chr(10), ' ')}...")

    print("\n" + "=" * 72)
    print(f"RAG PANEL BENCHMARK RESULT: {passed}/{len(PANEL_QUESTIONS)} PASSED")
    print("=" * 72)
    return 0 if passed == len(PANEL_QUESTIONS) else 1


if __name__ == "__main__":
    sys.exit(run_benchmark())
