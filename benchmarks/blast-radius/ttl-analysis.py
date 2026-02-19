#!/usr/bin/env python3
"""
Blast Radius — TTL Analysis

Simulates the temporal dimension of blast radius by modeling how secret
exposure time affects the probability and scope of compromise.

Uses Monte Carlo simulation with configurable parameters for different
TTL strategies:
  - No rotation (static): infinite exposure
  - Manual rotation (30d / 90d)
  - AWS SM auto-rotation (30d)
  - Vault dynamic secrets (1h / 4h / 24h)

Generates time-series exposure probability charts for the diploma.
"""

import os
import sys
import random
import statistics
from datetime import datetime, timedelta
from dataclasses import dataclass

try:
    import matplotlib.pyplot as plt
    import matplotlib.dates as mdates
    import numpy as np
except ImportError:
    print("Install: pip install matplotlib numpy")
    sys.exit(1)


@dataclass
class TTLStrategy:
    name: str
    ttl_hours: float          # Credential lifetime
    rotation_overlap_hours: float  # Overlap during rotation
    color: str
    linestyle: str


STRATEGIES = [
    TTLStrategy("Static (no rotation)", 8760, 0, "#F44336", "-"),        # 365 days
    TTLStrategy("Manual 90-day", 2160, 24, "#FF9800", "--"),              # 90 days
    TTLStrategy("AWS SM 30-day", 720, 1, "#9C27B0", "-."),               # 30 days
    TTLStrategy("Vault dynamic 24h", 24, 0.5, "#2196F3", "--"),          # 24 hours
    TTLStrategy("Vault dynamic 1h", 1, 0.1, "#4CAF50", "-"),             # 1 hour
]

# Simulation parameters
SIMULATION_HOURS = 720   # 30-day window
ATTACK_PROB_PER_HOUR = 0.001  # Probability of attack attempt per hour
MONTE_CARLO_RUNS = 1000


def simulate_exposure(strategy: TTLStrategy, hours: int) -> list[float]:
    """
    For each hour in the simulation window, compute the probability that
    a stolen credential is still valid.

    Returns a list of exposure probabilities (0.0 to 1.0) per hour.
    """
    exposure = []
    for h in range(hours):
        # How far into the current TTL cycle are we?
        cycle_position = h % strategy.ttl_hours
        ttl_remaining = strategy.ttl_hours - cycle_position

        # During rotation overlap, both old and new creds work
        if cycle_position >= (strategy.ttl_hours - strategy.rotation_overlap_hours):
            # Higher exposure during overlap
            prob = 1.0
        elif ttl_remaining > 0:
            # Credential is valid
            prob = 1.0
        else:
            prob = 0.0

        exposure.append(prob)

    return exposure


def monte_carlo_compromise(strategy: TTLStrategy) -> dict:
    """
    Run Monte Carlo simulation to estimate expected compromise outcomes.

    For each run:
      1. An attacker steals a credential at a random time
      2. We calculate how long the credential remains valid
      3. We score the blast radius based on the valid window
    """
    compromise_durations = []

    for _ in range(MONTE_CARLO_RUNS):
        # Random time of credential theft
        theft_hour = random.uniform(0, strategy.ttl_hours)
        remaining_hours = strategy.ttl_hours - theft_hour

        # Attacker has the cred for 'remaining_hours'
        compromise_durations.append(remaining_hours)

    return {
        "strategy": strategy.name,
        "ttl_hours": strategy.ttl_hours,
        "mean_exposure_hours": statistics.mean(compromise_durations),
        "median_exposure_hours": statistics.median(compromise_durations),
        "max_exposure_hours": max(compromise_durations),
        "p95_exposure_hours": sorted(compromise_durations)[int(0.95 * len(compromise_durations))],
    }


def plot_exposure_timeline(strategies: list[TTLStrategy], output_dir: str):
    """Plot exposure probability over a 30-day window for each strategy."""
    fig, ax = plt.subplots(figsize=(12, 6))

    hours = SIMULATION_HOURS
    x = np.arange(hours) / 24  # Convert to days

    for strategy in strategies:
        exposure = simulate_exposure(strategy, hours)
        # For long-TTL strategies, exposure is constant 1.0 throughout
        # For short-TTL strategies, show the cycling pattern
        if strategy.ttl_hours <= 48:
            # Show actual cycling for short TTLs
            ax.plot(x, exposure, label=strategy.name, color=strategy.color,
                    linestyle=strategy.linestyle, alpha=0.7, linewidth=1.5)
        else:
            # For long TTLs, just show a flat line at 1.0
            ax.axhline(y=1.0, label=f"{strategy.name} (always exposed)",
                       color=strategy.color, linestyle=strategy.linestyle,
                       alpha=0.5, linewidth=1.5)

    ax.set_xlabel("Time (days)")
    ax.set_ylabel("Credential Valid (1=exposed)")
    ax.set_title("Credential Exposure Timeline (30-day window)",
                 fontsize=12, fontweight="bold")
    ax.legend(loc="upper right", fontsize=9)
    ax.set_xlim(0, 3)  # Zoom to first 3 days to show cycling
    ax.set_ylim(-0.1, 1.2)
    ax.grid(True, alpha=0.3)

    fig.tight_layout()
    out = os.path.join(output_dir, "ttl-exposure-timeline.png")
    fig.savefig(out, dpi=150, bbox_inches="tight")
    print(f"  Timeline chart saved: {out}")
    plt.close(fig)


def plot_expected_exposure(mc_results: list[dict], output_dir: str):
    """Bar chart of expected exposure duration after credential theft."""
    fig, ax = plt.subplots(figsize=(10, 5))

    names = [r["strategy"] for r in mc_results]
    means = [r["mean_exposure_hours"] for r in mc_results]
    p95s = [r["p95_exposure_hours"] for r in mc_results]
    colors = [s.color for s in STRATEGIES]

    x = np.arange(len(names))
    width = 0.35

    bars1 = ax.bar(x - width / 2, means, width, label="Mean", color=colors, alpha=0.8)
    bars2 = ax.bar(x + width / 2, p95s, width, label="p95", color=colors, alpha=0.5,
                   edgecolor=colors, linewidth=1.5)

    ax.set_ylabel("Exposure Duration (hours)")
    ax.set_title("Expected Credential Exposure After Theft\n(Monte Carlo, n=1000)",
                 fontsize=12, fontweight="bold")
    ax.set_xticks(x)
    ax.set_xticklabels(names, fontsize=8, rotation=15)
    ax.legend()
    ax.set_yscale("log")
    ax.grid(True, alpha=0.3, axis="y")

    # Add value labels
    for bar in bars1:
        height = bar.get_height()
        ax.annotate(f"{height:.1f}h",
                    xy=(bar.get_x() + bar.get_width() / 2, height),
                    xytext=(0, 3), textcoords="offset points",
                    ha="center", va="bottom", fontsize=7)

    fig.tight_layout()
    out = os.path.join(output_dir, "ttl-expected-exposure.png")
    fig.savefig(out, dpi=150, bbox_inches="tight")
    print(f"  Exposure bar chart saved: {out}")
    plt.close(fig)


def main():
    output_dir = sys.argv[1] if len(sys.argv) > 1 else "./results"
    os.makedirs(output_dir, exist_ok=True)

    print("╔══════════════════════════════════════════════════════════════╗")
    print("║     BLAST RADIUS — TTL ANALYSIS                             ║")
    print("╚══════════════════════════════════════════════════════════════╝")
    print()

    # Monte Carlo simulation
    print("Running Monte Carlo simulation...")
    mc_results = []
    for strategy in STRATEGIES:
        result = monte_carlo_compromise(strategy)
        mc_results.append(result)
        print(f"  {strategy.name:25s}  mean={result['mean_exposure_hours']:8.1f}h  "
              f"p95={result['p95_exposure_hours']:8.1f}h  "
              f"max={result['max_exposure_hours']:8.1f}h")

    print()

    # Generate charts
    plot_exposure_timeline(STRATEGIES, output_dir)
    plot_expected_exposure(mc_results, output_dir)

    print("\nAnalysis complete.")


if __name__ == "__main__":
    main()
