#!/usr/bin/env python3
"""
Machine-learning modelling attack on the measured C4TERO responses, as in the base paper
(binary GLM logistic regression; the paper reports 52 % prediction accuracy, 50 % = guessing).

Challenge-response pairs (CRPs) come from the alpha campaign of each board (results/<board>/campaign.csv):
64 cells x 8 Conf = 512 CRPs per board. Challenge = cell address (6 bits) + Conf (3 bits);
response = majority bit of the 500 evaluations at the 6 ms waiting time.

Attacks
  A  same board: logistic regression trained on 80 % of the CRPs, tested on the other 20 %
     (5-fold cross-validation, repeated 20 times with different shuffles)
       A1 features = the 9 challenge bits (the paper's setting)
       A2 features = one-hot cell (64) + one-hot Conf (8): a stronger attacker that can learn per-cell
          and per-Conf bias
  B  cross board (cloning): train on all CRPs of one board, predict another board

The baseline is always guessing the more common bit of the test set. An attack is only meaningful
if it beats that baseline clearly. Usage:
    python sw/ml_attack.py results/b1 results/b2 results/b3
Writes results/ml_attack.md.
"""
import csv
import os
import sys

import numpy as np


def load_crps(board):
    path = os.path.join(board, "campaign.csv")
    rows = [r for r in csv.DictReader(open(path)) if r["wait"] == "6ms"]
    cells = np.array([int(r["cell"]) for r in rows])
    confs = np.array([int(r["conf"]) for r in rows])
    y = np.array([1 if int(r["ones"]) * 2 >= int(r["n"]) else 0 for r in rows])
    return cells, confs, y


def feats_bits(cells, confs):
    b = [((cells >> k) & 1) for k in range(6)] + [((confs >> k) & 1) for k in range(3)]
    return np.stack(b, axis=1).astype(float)


def feats_onehot(cells, confs):
    X = np.zeros((len(cells), 64 + 8))
    X[np.arange(len(cells)), cells] = 1
    X[np.arange(len(cells)), 64 + confs] = 1
    return X


def fit_logreg(X, y, l2=1e-2, iters=3000, lr=0.5):
    Xb = np.hstack([X, np.ones((len(X), 1))])
    w = np.zeros(Xb.shape[1])
    for _ in range(iters):
        p = 1 / (1 + np.exp(-Xb @ w))
        g = Xb.T @ (p - y) / len(y) + l2 * np.r_[w[:-1], 0]
        w -= lr * g
    return w


def predict(w, X):
    Xb = np.hstack([X, np.ones((len(X), 1))])
    return (Xb @ w > 0).astype(int)


def cv_accuracy(X, y, folds=5, repeats=20, seed=1):
    rng = np.random.default_rng(seed)
    acc, base = [], []
    for _ in range(repeats):
        idx = rng.permutation(len(y))
        for f in range(folds):
            te = idx[f::folds]
            tr = np.setdiff1d(idx, te)
            w = fit_logreg(X[tr], y[tr])
            acc.append(np.mean(predict(w, X[te]) == y[te]))
            base.append(max(np.mean(y[te]), 1 - np.mean(y[te])))
    return float(np.mean(acc)), float(np.std(acc)), float(np.mean(base))


def main():
    boards = sys.argv[1:]
    if not boards:
        raise SystemExit(__doc__)
    data = {os.path.basename(b.rstrip("/\\")): load_crps(b) for b in boards}
    lines = ["# Machine-learning modelling attack (logistic regression)", "",
             "Base paper [1]: binary GLM logistic regression, prediction accuracy 52 % (50 % = guessing).", "",
             "## A. Same board: train on 80 %, predict 20 % (5-fold CV x 20)", "",
             "| Board | CRPs | ones | A1: 9 challenge bits | A2: one-hot cell + Conf | guess-majority baseline |",
             "|---|---|---|---|---|---|"]
    for name, (c, k, y) in data.items():
        a1 = cv_accuracy(feats_bits(c, k), y)
        a2 = cv_accuracy(feats_onehot(c, k), y)
        lines.append(f"| {name} | {len(y)} | {y.mean():.3f} | {a1[0]*100:.1f} % +- {a1[1]*100:.1f} | "
                     f"{a2[0]*100:.1f} % +- {a2[1]*100:.1f} | {a1[2]*100:.1f} % |")
    if len(data) > 1:
        lines += ["", "## B. Cross board (cloning): train on one board, predict another", "",
                  "| Train -> test | A1 accuracy | A2 accuracy | guess-majority baseline |", "|---|---|---|---|"]
        names = list(data)
        for a in names:
            for b in names:
                if a == b:
                    continue
                ca, ka, ya = data[a]
                cb, kb, yb = data[b]
                w1 = fit_logreg(feats_bits(ca, ka), ya)
                w2 = fit_logreg(feats_onehot(ca, ka), ya)
                acc1 = np.mean(predict(w1, feats_bits(cb, kb)) == yb)
                acc2 = np.mean(predict(w2, feats_onehot(cb, kb)) == yb)
                lines.append(f"| {a} -> {b} | {acc1*100:.1f} % | {acc2*100:.1f} % | "
                             f"{max(yb.mean(), 1-yb.mean())*100:.1f} % |")
    lines += ["", "Reading: accuracy close to the guess-majority baseline (and to 50 %) means the responses cannot "
              "be predicted from the challenge. A2 can exceed A1 because the 8 configurations of one cell are "
              "correlated (they share multiplexer selectors, the beta factor of [1]); that is why calibration "
              "picks the two least-correlated configurations per cell."]
    os.makedirs("results", exist_ok=True)
    open(os.path.join("results", "ml_attack.md"), "w").write("\n".join(lines) + "\n")
    print("\n".join(lines))
    print("\nsaved results/ml_attack.md")


if __name__ == "__main__":
    main()
