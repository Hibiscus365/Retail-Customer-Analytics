"""Validate the published aggregate K-means results without private inputs."""
import csv
import math
from pathlib import Path

def check(path):
    with path.open(encoding="utf-8-sig", newline="") as stream:
        rows = list(csv.DictReader(stream))
    methods = {"Raw_StandardScaler", "Log_StandardScaler", "Log_StandardScaler_Weighted"}
    expected = {(m, k) for m in methods for k in range(2, 11)}
    actual = {(r["method"], int(r["k"])) for r in rows}
    if len(rows) != len(expected) or actual != expected:
        raise ValueError("Expected one row per method and k (3 x 9)")
    for row in rows:
        for key in ("silhouette_score", "calinski_harabasz", "davies_bouldin", "ari_mean"):
            if not math.isfinite(float(row[key])):
                raise ValueError(f"Invalid {key}")
        if not -1 <= float(row["ari_mean"]) <= 1:
            raise ValueError("ARI out of bounds")
    selected = next(r for r in rows if r["method"] == "Log_StandardScaler_Weighted" and int(r["k"]) == 4)
    ari = float(selected["ari_mean"])
    if round(ari, 4) != 0.9991:
        raise ValueError("Selected mean ARI differs from the published snapshot")
    print(f"PASS | {len(actual)} configurations | Weighted log RFM, K=4 | mean ARI {ari:.4f}")

if __name__ == "__main__":
    check(Path(__file__).resolve().parents[1] / "results" / "kmeans_model_evaluation.csv")
