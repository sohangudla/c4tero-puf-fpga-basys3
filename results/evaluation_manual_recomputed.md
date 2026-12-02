# C4TERO measured results

Boards: b1, b2, b3 (Basys-3, XC7A35T, room temperature).
Reference key of each board = bitwise majority of its evaluations; BER = mean HD to it.

| Metric | native | calibrated | calibrated + TMV11 | Paper (native, 10 x XC7A100T) |
|---|---|---|---|---|
| BER (intra-HD) | 1.883% | 0.000% | 0.000% | 3.07 % |
| Unstable bit ratio | 12.24% | 0.00% | 0.00% | 18.91 % |
| Uniqueness (inter-HD) | 0.5625 | 0.5312 | 0.5312 | 0.4908 |
| Uniformity | 0.4922 | 0.4896 | 0.4896 | 0.4770 |
| Shannon entropy | 0.9889 | 0.9968 | 0.9968 | 0.9985 |
| Lags outside 95 % ACF bound | 2.6% | 3.1% | 3.1% | within +-0.0472 |
| Evaluations per board | 100 | 100 | 20 | 500 |

## Is the systematic skew small enough? (native data)

Model: bit = sign(s + X), X ~ N(0, sigma); uniformity = Phi(s/sigma), inter-chip HD = 2p(1-p).
- STA skew s = 28.8 ps (mean of reports/loop_delays.csv), measured uniformity p = 0.4922
- implied process variation sigma = 1471.2 ps
- inter-chip HD predicted from p: 0.500; measured: 0.562
- pass criterion is the measured inter-chip HD close to 0.5, not uniformity.
- predicted and measured HD agreeing supports the model; a large gap means another effect dominates.

## Skew groups: cells grouped by known post-route skew (native data)

Cells are grouped by their post-route branch skew (reports/loop_delays.csv). The model predicts the bias |uniformity - 0.5| to grow with skew; each group gives its own sigma estimate.

| skew (ps) | cells | observations | uniformity (+-1 s.e.) | predicted at sigma=20 ps | implied sigma (ps) | inter-chip HD | HD from uniformity | predicted HD |
|---|---|---|---|---|---|---|---|---|
| 20 | 23-45 | 138 | 0.558 +- 0.042 | 0.841 | 137.1 | 0.609 | 0.493 | 0.267 |
| 32 | 0-22 | 138 | 0.478 +- 0.043 | 0.945 | 587.0 | 0.565 | 0.499 | 0.104 |
| 36 | 46-63 | 108 | 0.426 +- 0.048 | 0.964 | 192.8 | 0.500 | 0.489 | 0.069 |

- decisive test: is the 20 ps group clearly less biased than the others? **not resolved** (gap -0.036, 2 s.e. = 0.127). yes: branch skew drives the bias; no: something else dominates. Groups whose predicted uniformities differ by less than about 2 s.e. (here the higher-skew groups) cannot be ordered with this many boards.
- the implied sigma values of the groups agreeing supports the model; disagreement is itself a finding.

- b1: stable OC(i) 64/64, stable OC(i+64) 64/64; die temperature: 39.87 degC, 39.62 degC

- b2: stable OC(i) 64/64, stable OC(i+64) 64/64; die temperature: 32.11 degC, 31.5 degC, 32.61 degC, 32.36 degC

- b3: stable OC(i) 64/64, stable OC(i+64) 64/64; die temperature: 33.22 degC, 33.84 degC, 35.68 degC, 34.82 degC
