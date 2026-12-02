# Machine-learning modelling attack (logistic regression)

Base paper [1]: binary GLM logistic regression, prediction accuracy 52 % (50 % = guessing).

## A. Same board: train on 80 %, predict 20 % (5-fold CV x 20)

| Board | CRPs | ones | A1: 9 challenge bits | A2: one-hot cell + Conf | guess-majority baseline |
|---|---|---|---|---|---|
| b1 | 512 | 0.426 | 54.7 % +- 4.3 | 62.7 % +- 4.5 | 57.5 % |
| b2 | 512 | 0.510 | 57.1 % +- 4.6 | 64.4 % +- 4.4 | 53.6 % |
| b3 | 512 | 0.525 | 59.1 % +- 4.3 | 67.3 % +- 4.6 | 54.1 % |

## B. Cross board (cloning): train on one board, predict another

| Train -> test | A1 accuracy | A2 accuracy | guess-majority baseline |
|---|---|---|---|
| b1 -> b2 | 51.4 % | 45.1 % | 51.0 % |
| b1 -> b3 | 45.5 % | 49.0 % | 52.5 % |
| b2 -> b1 | 52.5 % | 49.6 % | 57.4 % |
| b2 -> b3 | 52.0 % | 54.9 % | 52.5 % |
| b3 -> b1 | 45.5 % | 47.7 % | 57.4 % |
| b3 -> b2 | 52.7 % | 57.2 % | 51.0 % |

Reading: accuracy close to the guess-majority baseline (and to 50 %) means the responses cannot be predicted from the challenge. A2 can exceed A1 because the 8 configurations of one cell are correlated (they share multiplexer selectors, the beta factor of [1]); that is why calibration picks the two least-correlated configurations per cell.
