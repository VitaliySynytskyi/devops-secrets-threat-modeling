#!/usr/bin/env python3
"""
Analyze vegeta benchmark results and generate charts for the diploma.
Produces:
  - Latency vs. throughput line chart (p50, p95, p99)
  - Comparison bar chart: KV read vs KV write vs Dynamic secrets
  - CSV summary table
"""

import json
import csv
import os
import sys
import subprocess
from pathlib import Path
from datetime import datetime

try:
    import matplotlib.pyplot as plt
    import matplotlib.ticker as ticker
    import numpy as np
except ImportError:
    print("Install dependencies: pip install matplotlib numpy")
    sys.exit(1)


def parse_vegeta_report(bin_path: str) -> dict:
    """Run vegeta report -type=json on a .bin file and parse results."""
    result = subprocess.run(
        ["vegeta", "report", "-type=json"],
        stdin=open(bin_path, "rb"),
        capture_output=True,
        text=True,
    )
    if result.returncode != 0:
        print(f"  Warning: Could not parse {bin_path}: {result.stderr}")
        return {}
    return json.loads(result.stdout)


def extract_metrics(report: dict) -> dict:
    """Extract key metrics from a vegeta JSON report."""
    latencies = report.get("latencies", {})
    return {
        "rate": report.get("rate", 0),
        "throughput": report.get("throughput", 0),
        "duration_ns": report.get("duration", 0),
        "requests": report.get("requests", 0),
        "success_ratio": report.get("success", 0),
        "p50_ms": latencies.get("50th", 0) / 1e6,
        "p95_ms": latencies.get("95th", 0) / 1e6,
        "p99_ms": latencies.get("99th", 0) / 1e6,
        "max_ms": latencies.get("max", 0) / 1e6,
        "mean_ms": latencies.get("mean", 0) / 1e6,
    }


def categorize_tests(results_dir: str) -> dict:
    """Group .bin files by test category."""
    categories = {}
    for f in sorted(Path(results_dir).glob("*.bin")):
        name = f.stem
        # Extract category (everything before the rate)
        parts = name.rsplit("-", 1)
        if len(parts) == 2:
            category = parts[0]
            rate_str = parts[1].replace("rps", "")
        else:
            category = name
            rate_str = "0"

        if category not in categories:
            categories[category] = []

        report = parse_vegeta_report(str(f))
        if report:
            metrics = extract_metrics(report)
            metrics["target_rate"] = int(rate_str) if rate_str.isdigit() else 0
            categories[category].append(metrics)

    # Sort each category by target rate
    for cat in categories:
        categories[cat].sort(key=lambda x: x["target_rate"])

    return categories


def plot_latency_vs_throughput(categories: dict, output_dir: str):
    """Latency percentiles vs. target request rate."""
    fig, axes = plt.subplots(1, len(categories), figsize=(6 * len(categories), 5),
                             squeeze=False, sharey=True)

    for idx, (cat, data) in enumerate(categories.items()):
        ax = axes[0][idx]
        rates = [d["target_rate"] for d in data]
        p50 = [d["p50_ms"] for d in data]
        p95 = [d["p95_ms"] for d in data]
        p99 = [d["p99_ms"] for d in data]

        ax.plot(rates, p50, "o-", label="p50", color="#2196F3", linewidth=2)
        ax.plot(rates, p95, "s--", label="p95", color="#FF9800", linewidth=2)
        ax.plot(rates, p99, "^:", label="p99", color="#F44336", linewidth=2)

        ax.set_title(cat.replace("-", " ").title(), fontsize=12, fontweight="bold")
        ax.set_xlabel("Target Rate (req/s)")
        ax.set_ylabel("Latency (ms)")
        ax.legend()
        ax.grid(True, alpha=0.3)
        ax.yaxis.set_major_formatter(ticker.FormatStrFormatter("%.1f"))

    fig.suptitle("Vault Latency vs. Throughput", fontsize=14, fontweight="bold")
    fig.tight_layout()
    out = os.path.join(output_dir, "latency-vs-throughput.png")
    fig.savefig(out, dpi=150, bbox_inches="tight")
    print(f"  Chart saved: {out}")
    plt.close(fig)


def plot_comparison_bar(categories: dict, output_dir: str):
    """Bar chart comparing categories at the same rate."""
    # Find a common rate across all categories
    all_rates = set()
    for data in categories.values():
        all_rates.update(d["target_rate"] for d in data)

    target_rate = 100 if 100 in all_rates else max(all_rates) if all_rates else 0

    fig, ax = plt.subplots(figsize=(8, 5))
    cats = []
    p50_vals = []
    p99_vals = []

    for cat, data in categories.items():
        match = [d for d in data if d["target_rate"] == target_rate]
        if match:
            cats.append(cat.replace("-", "\n"))
            p50_vals.append(match[0]["p50_ms"])
            p99_vals.append(match[0]["p99_ms"])

    x = np.arange(len(cats))
    width = 0.35

    ax.bar(x - width / 2, p50_vals, width, label="p50", color="#2196F3", alpha=0.8)
    ax.bar(x + width / 2, p99_vals, width, label="p99", color="#F44336", alpha=0.8)

    ax.set_ylabel("Latency (ms)")
    ax.set_title(f"Vault Operations Comparison @ {target_rate} req/s",
                 fontsize=12, fontweight="bold")
    ax.set_xticks(x)
    ax.set_xticklabels(cats)
    ax.legend()
    ax.grid(True, alpha=0.3, axis="y")

    # Add value labels on bars
    for bars in [ax.containers[0], ax.containers[1]]:
        ax.bar_label(bars, fmt="%.1f", padding=3, fontsize=8)

    fig.tight_layout()
    out = os.path.join(output_dir, "operations-comparison.png")
    fig.savefig(out, dpi=150, bbox_inches="tight")
    print(f"  Chart saved: {out}")
    plt.close(fig)


def export_csv(categories: dict, output_dir: str):
    """Export all metrics to CSV for use in the diploma."""
    out = os.path.join(output_dir, "benchmark-results.csv")
    with open(out, "w", newline="") as f:
        writer = csv.writer(f)
        writer.writerow([
            "category", "target_rate", "actual_throughput",
            "p50_ms", "p95_ms", "p99_ms", "max_ms", "mean_ms",
            "requests", "success_ratio",
        ])
        for cat, data in categories.items():
            for d in data:
                writer.writerow([
                    cat, d["target_rate"], f"{d['throughput']:.2f}",
                    f"{d['p50_ms']:.2f}", f"{d['p95_ms']:.2f}",
                    f"{d['p99_ms']:.2f}", f"{d['max_ms']:.2f}",
                    f"{d['mean_ms']:.2f}", d["requests"],
                    f"{d['success_ratio']:.4f}",
                ])
    print(f"  CSV saved: {out}")


def main():
    if len(sys.argv) < 2:
        results_dir = max(
            Path("./results").iterdir(),
            key=lambda p: p.stat().st_mtime,
            default=None,
        )
        if results_dir is None:
            print("Usage: python analyze.py <results-dir>")
            sys.exit(1)
        results_dir = str(results_dir)
    else:
        results_dir = sys.argv[1]

    print(f"Analyzing results from: {results_dir}")
    print("")

    categories = categorize_tests(results_dir)
    if not categories:
        print("No .bin files found in the results directory.")
        sys.exit(1)

    print(f"Found {len(categories)} test categories:")
    for cat, data in categories.items():
        print(f"  {cat}: {len(data)} rate points")
    print("")

    plot_latency_vs_throughput(categories, results_dir)
    plot_comparison_bar(categories, results_dir)
    export_csv(categories, results_dir)

    print("\nAnalysis complete.")


if __name__ == "__main__":
    main()
