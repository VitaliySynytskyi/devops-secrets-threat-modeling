#!/usr/bin/env python3
"""
Blast Radius — Scope Analysis

Compares the blast radius (scope of compromise) for different secret
management approaches:
  1. Static secrets in K8s Secrets / Env vars
  2. Vault static secrets (KV v2)
  3. Vault dynamic secrets (database engine)
  4. AWS Secrets Manager + Lambda rotation

Generates a comparison table and radar chart for the diploma.
"""

import os
import sys
import json
from datetime import datetime

try:
    import matplotlib.pyplot as plt
    import numpy as np
except ImportError:
    print("Install: pip install matplotlib numpy")
    sys.exit(1)


# ─── Blast Radius Model ─────────────────────────────────────────────
# Each approach is scored 1-10 on multiple dimensions (lower = better = smaller blast radius)
APPROACHES = {
    "K8s Secrets\n(env vars)": {
        "Exposure Duration": 10,   # Until manual rotation
        "Credential Scope": 8,     # Full DB access, long-lived
        "Lateral Movement": 7,     # Can pivot with static creds
        "Detection Difficulty": 8,  # No audit trail
        "Recovery Time": 9,        # Manual rotation required
        "Compliance Risk": 9,      # No rotation policy
    },
    "Vault KV\n(static)": {
        "Exposure Duration": 6,    # Until policy refresh
        "Credential Scope": 5,     # Scoped by policy
        "Lateral Movement": 4,     # Token-based, scoped
        "Detection Difficulty": 3,  # Vault audit log
        "Recovery Time": 5,        # Revoke token, re-auth
        "Compliance Risk": 4,      # Audit trail exists
    },
    "Vault Dynamic\n(database)": {
        "Exposure Duration": 2,    # TTL: 1h (auto-expire)
        "Credential Scope": 3,     # Unique per pod
        "Lateral Movement": 2,     # Short-lived, unique creds
        "Detection Difficulty": 2,  # Full audit + unique user
        "Recovery Time": 1,        # Creds auto-expire
        "Compliance Risk": 2,      # Auto-rotation, audit
    },
    "AWS SM\n(+ rotation)": {
        "Exposure Duration": 4,    # 30-day rotation
        "Credential Scope": 6,     # Shared credential
        "Lateral Movement": 5,     # IAM-scoped
        "Detection Difficulty": 4,  # CloudTrail
        "Recovery Time": 4,        # Rotate immediately
        "Compliance Risk": 3,      # Automated rotation
    },
}


def print_comparison_table():
    """Print an ASCII comparison table."""
    dimensions = list(next(iter(APPROACHES.values())).keys())

    print("═══ BLAST RADIUS COMPARISON TABLE (1=best, 10=worst) ═══")
    print()

    # Header
    header = f"{'Dimension':<25}"
    for approach in APPROACHES:
        label = approach.replace("\n", " ")
        header += f" {label:>16}"
    print(header)
    print("-" * len(header))

    # Rows
    for dim in dimensions:
        row = f"{dim:<25}"
        for approach, scores in APPROACHES.items():
            row += f" {scores[dim]:>16}"
        print(row)

    # Total
    print("-" * len(header))
    total_row = f"{'TOTAL':<25}"
    for approach, scores in APPROACHES.items():
        total_row += f" {sum(scores.values()):>16}"
    print(total_row)
    print()


def plot_radar_chart(output_dir: str):
    """Generate a radar (spider) chart comparing all approaches."""
    dimensions = list(next(iter(APPROACHES.values())).keys())
    N = len(dimensions)
    angles = np.linspace(0, 2 * np.pi, N, endpoint=False).tolist()
    angles += angles[:1]  # close the polygon

    fig, ax = plt.subplots(figsize=(8, 8), subplot_kw=dict(polar=True))

    colors = ["#F44336", "#FF9800", "#4CAF50", "#2196F3"]
    for idx, (approach, scores) in enumerate(APPROACHES.items()):
        values = [scores[d] for d in dimensions]
        values += values[:1]
        label = approach.replace("\n", " ")
        ax.plot(angles, values, "o-", linewidth=2, label=label, color=colors[idx])
        ax.fill(angles, values, alpha=0.1, color=colors[idx])

    ax.set_xticks(angles[:-1])
    ax.set_xticklabels(dimensions, fontsize=9)
    ax.set_ylim(0, 10)
    ax.set_yticks([2, 4, 6, 8, 10])
    ax.set_yticklabels(["2", "4", "6", "8", "10"], fontsize=8)
    ax.set_title("Blast Radius Comparison\n(lower = better)",
                 fontsize=14, fontweight="bold", pad=20)
    ax.legend(loc="upper right", bbox_to_anchor=(1.3, 1.1), fontsize=9)

    fig.tight_layout()
    out = os.path.join(output_dir, "blast-radius-radar.png")
    fig.savefig(out, dpi=150, bbox_inches="tight")
    print(f"  Radar chart saved: {out}")
    plt.close(fig)


def plot_total_bar(output_dir: str):
    """Bar chart of total blast radius scores."""
    fig, ax = plt.subplots(figsize=(8, 5))

    labels = [a.replace("\n", " ") for a in APPROACHES.keys()]
    totals = [sum(s.values()) for s in APPROACHES.values()]
    colors = ["#F44336", "#FF9800", "#4CAF50", "#2196F3"]

    bars = ax.barh(labels, totals, color=colors, alpha=0.8, height=0.5)
    ax.set_xlabel("Total Blast Radius Score (lower = better)")
    ax.set_title("Secret Management — Blast Radius Total Score",
                 fontsize=12, fontweight="bold")
    ax.set_xlim(0, 60)
    ax.bar_label(bars, padding=5, fontsize=10, fontweight="bold")
    ax.grid(True, alpha=0.3, axis="x")
    ax.invert_yaxis()

    fig.tight_layout()
    out = os.path.join(output_dir, "blast-radius-total.png")
    fig.savefig(out, dpi=150, bbox_inches="tight")
    print(f"  Bar chart saved: {out}")
    plt.close(fig)


def export_json(output_dir: str):
    """Export model data as JSON for further processing."""
    out = os.path.join(output_dir, "blast-radius-model.json")
    export_data = {}
    for approach, scores in APPROACHES.items():
        key = approach.replace("\n", " ")
        export_data[key] = {**scores, "total": sum(scores.values())}
    with open(out, "w") as f:
        json.dump(export_data, f, indent=2)
    print(f"  JSON saved: {out}")


def main():
    output_dir = sys.argv[1] if len(sys.argv) > 1 else "./results"
    os.makedirs(output_dir, exist_ok=True)

    print("╔══════════════════════════════════════════════════════════════╗")
    print("║     BLAST RADIUS — SCOPE ANALYSIS                           ║")
    print("╚══════════════════════════════════════════════════════════════╝")
    print()

    print_comparison_table()
    plot_radar_chart(output_dir)
    plot_total_bar(output_dir)
    export_json(output_dir)

    print("\nAnalysis complete.")


if __name__ == "__main__":
    main()
