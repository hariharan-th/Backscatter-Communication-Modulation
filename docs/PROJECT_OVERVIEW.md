# Project Overview

## Working title

**Risk-Budgeted Ambient Backscatter Mode Selection under Interference Shift**

## Summary

This project is a MATLAB Monte Carlo simulation of an ambient backscatter link. It studies a reader-side policy that selects between OOK and BPSK tag modulation using pilot observations. A calibrated risk score controls OOK use, while a separate signal-shift monitor can trigger a BPSK fallback latch.

The project is intended as an internship learning and simulation study. It does not claim a proven novelty or a validated reliability guarantee outside the modeled calibration setting.

## Motivation

Ambient backscatter reuses an existing radio waveform, so the reader observes a combination of the direct source path, the tag-reflected path, and receiver disturbance. Waveform type, SNR, and interference can affect whether the tag's bits are decoded reliably.

The simulation provides a way to compare fixed modulation choices with a simple adaptive controller across several modeled source and interference conditions.

## Link and controller model

1. Generate an ambient waveform and pass it through modeled direct and tag-reflected channels.
2. Add receiver noise and a selected interference case.
3. Use known OOK pilot states to estimate the received states and calculate a pilot-based risk score.
4. Calibrate an OOK decision threshold from simulated packets using simultaneous one-sided binomial confidence bounds over a finite threshold grid.
5. Monitor pilot features for distance from the calibration feature distribution.
6. Use BPSK if OOK risk is high or a shift alarm is active. Release the BPSK latch after the configured number of consecutive safe packets.
7. Measure packet violations, energy per correctly decoded bit, alarms, and mode switches.

## Scenarios and baselines

The generated ambient sources are a constant-envelope phase source, single-carrier QPSK, OFDM QPSK, and OFDM 16-QAM.

The interference cases are clean, tone, impulsive, burst, chirp, wideband, and mixed. Calibration uses clean, tone, and impulsive conditions. The held-out shift cases are stress tests.

The hybrid policy is compared with fixed OOK, fixed BPSK, and direct risk-based mode selection without the shift-aware latch.

## Default targets and outputs

- Packet BER limit: 5%
- Target packet-violation probability: 5%
- Quick profile: 4 SNR points, 3 test-interference cases, 40 packets per condition
- Full profile: 7 SNR points, 7 test-interference cases, 120 packets per condition

The script plots packet-violation rates for burst interference and saves a CSV table containing the tested conditions and policy metrics.

## Interpretation

The simulation is designed to show the trade-off between reliability-aware mode selection and energy use. Low-SNR conditions can remain unreliable even with BPSK. Therefore, the controller should not be presented as meeting its target for every scenario without evaluating the measured results.

Values at the plot floor can occur when zero violations are observed in a finite packet sample. They do not establish a true zero violation probability.

## Assumptions and limitations

- The reader has a synchronized reference copy of the ambient waveform.
- A mode-selection signal can be sent from reader to tag.
- The channel, noise, interference, and energy values are generated or specified by the simulation.
- The energy figures are normalized illustrative values, not measured device consumption.
- The binomial risk bound is limited to exchangeable in-distribution calibration and test packets under the modeled setup. The shifted-interference results are empirical only.
- Results are preliminary and require validation, sensitivity analysis, repeated random seeds, and comparison with relevant literature before supporting publication claims.

## Main implementation

[`matlab/Phase1_Ambient_Backscatter_RiskBudget.m`](../matlab/Phase1_Ambient_Backscatter_RiskBudget.m)
