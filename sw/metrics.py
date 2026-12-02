#!/usr/bin/env python3
"""
PUF quality metrics used in IEEE TCSI 72(2), 2025, Sec. IV.

All functions take 0/1 numpy arrays.
  * uniqueness:  mean pairwise inter-device HD of the reference keys, eq. (5)
  * intra-HD / BER: mean fraction of bits of each evaluation that differ from
    the reference (golden) key of the same board, eq. (6) at one condition
  * UBR:         fraction of bit positions that flip at least once
  * uniformity:  fraction of ones; Shannon entropy of that proportion
  * spatial ACF: autocorrelation of the response over cell lags, compared with
    the 95 % confidence bound +-1.96/sqrt(n) (the paper's +-0.0472 is such a
    bound computed over its data set)
The golden key of a board is the bitwise majority of its evaluations.
"""

import numpy as np


def hamming_fraction(a, b):
    return float(np.mean(np.asarray(a) != np.asarray(b)))


def golden_key(evals):
    """Bitwise majority over evaluations (n_evals x n_bits)."""
    return (np.mean(np.asarray(evals), axis=0) >= 0.5).astype(int)


def uniqueness(golden_keys):
    """Eq. (5): mean pairwise HD between the boards' reference keys."""
    k = [np.asarray(g) for g in golden_keys]
    if len(k) < 2:
        return float("nan")
    hds = [hamming_fraction(k[i], k[j]) for i in range(len(k)) for j in range(i + 1, len(k))]
    return float(np.mean(hds))


def intra_hd(golden, evals):
    """Eq. (6) at a single condition: mean HD of each evaluation to the reference (= BER)."""
    return float(np.mean([hamming_fraction(golden, e) for e in np.asarray(evals)]))


def ubr(evals):
    e = np.asarray(evals)
    return float(np.mean(np.any(e == 0, axis=0) & np.any(e == 1, axis=0)))


def uniformity(key):
    return float(np.mean(key))


def shannon_entropy(key):
    p1 = np.mean(key)
    if p1 in (0.0, 1.0):
        return 0.0
    return float(-(p1 * np.log2(p1) + (1 - p1) * np.log2(1 - p1)))


def spatial_acf(key, max_lag=None):
    """ACF for lags 1..max_lag and the 95 % confidence bound."""
    x = np.asarray(key, dtype=float)
    x = x - x.mean()
    n = len(x)
    max_lag = n // 2 if max_lag is None else max_lag
    var = np.dot(x, x)
    if var == 0:
        return np.zeros(max_lag), 1.96 / np.sqrt(n)
    acf = np.array([np.dot(x[:-l], x[l:]) / var for l in range(1, max_lag + 1)])
    return acf, 1.96 / np.sqrt(n)


def acf_outside_bound(key):
    """Fraction of lags whose ACF lies outside the 95 % bound (about 5 % for random data)."""
    acf, bound = spatial_acf(key)
    return float(np.mean(np.abs(acf) > bound)), bound


def tmv11(evals):
    """Majority of consecutive groups of 11 evaluations."""
    e = np.asarray(evals)
    g = len(e) // 11
    return np.array([(e[i * 11:(i + 1) * 11].sum(axis=0) >= 6).astype(int) for i in range(g)])


def summarise(boards):
    """boards: list of 2-D arrays (n_evals x 128) for one setting -> dict of metrics."""
    goldens = [golden_key(b) for b in boards]
    return {
        "boards": len(boards),
        "uniqueness": uniqueness(goldens),
        "ber": float(np.mean([intra_hd(g, b) for g, b in zip(goldens, boards)])),
        "ubr": float(np.mean([ubr(b) for b in boards])),
        "uniformity": float(np.mean([uniformity(g) for g in goldens])),
        "entropy": float(np.mean([shannon_entropy(g) for g in goldens])),
        "acf_outside": float(np.mean([acf_outside_bound(g)[0] for g in goldens])),
        "acf_bound": acf_outside_bound(goldens[0])[1],
    }
