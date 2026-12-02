# C4TERO measured results

Boards: b1_auto, b2_auto, b3_auto (Basys-3, XC7A35T, room temperature).
Reference key of each board = bitwise majority of its evaluations; BER = mean HD to it.

| Metric | native | Paper (native, 10 x XC7A100T) |
|---|---|---|
| BER (intra-HD) | 0.672% | 3.07 % |
| Unstable bit ratio | 3.39% | 18.91 % |
| Uniqueness (inter-HD) | 0.1458 | 0.4908 |
| Uniformity | 0.3646 | 0.4770 |
| Shannon entropy | 0.9449 | 0.9985 |
| Lags outside 95 % ACF bound | 7.8% | within +-0.0472 |
| Evaluations per board | 100 | 500 |

## Is the systematic skew small enough? (native data)

Model: bit = sign(s + X), X ~ N(0, sigma); uniformity = Phi(s/sigma), inter-chip HD = 2p(1-p).
- STA skew s = 417.4 ps (mean of reports/loop_delays_auto.csv), measured uniformity p = 0.3646
- implied process variation sigma = 1205.5 ps
- inter-chip HD predicted from p: 0.463; measured: 0.146
- pass criterion is the measured inter-chip HD close to 0.5, not uniformity.
- predicted and measured HD agreeing supports the model; a large gap means another effect dominates.

## Skew groups: cells grouped by known post-route skew (native data)

Cells are grouped by their post-route branch skew (reports/loop_delays_auto.csv). The model predicts the bias |uniformity - 0.5| to grow with skew; each group gives its own sigma estimate.

| skew (ps) | cells | observations | uniformity (+-1 s.e.) | predicted at sigma=20 ps | implied sigma (ps) | inter-chip HD | HD from uniformity | predicted HD |
|---|---|---|---|---|---|---|---|---|
| 56 | 16 cells, 8-105 ps | 96 | 0.385 +- 0.050 | 0.997 | 192.3 | 0.188 | 0.474 | 0.005 |
| 224 | 16 cells, 107-331 ps | 96 | 0.448 +- 0.051 | 1.000 | 1710.9 | 0.125 | 0.495 | 0.000 |
| 538 | 16 cells, 345-699 ps | 96 | 0.448 +- 0.051 | 1.000 | 4109.2 | 0.167 | 0.495 | 0.000 |
| 852 | 16 cells, 725-1148 ps | 96 | 0.177 +- 0.039 | 1.000 | 919.6 | 0.104 | 0.291 | 0.000 |

- decisive test: is the 56 ps group clearly less biased than the others? **not resolved** (gap -0.062, 2 s.e. = 0.142). yes: branch skew drives the bias; no: something else dominates. Groups whose predicted uniformities differ by less than about 2 s.e. (here the higher-skew groups) cannot be ordered with this many boards.
- the implied sigma values of the groups agreeing supports the model; disagreement is itself a finding.

- b1_auto: stable OC(i) ?/64, stable OC(i+64) ?/64; die temperature: 34.08 degC

- b2_auto: stable OC(i) ?/64, stable OC(i+64) ?/64; die temperature: 31.13 degC

- b3_auto: stable OC(i) ?/64, stable OC(i+64) ?/64; die temperature: 32.98 degC
