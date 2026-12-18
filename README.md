# Risk-Budgeted Ambient Backscatter Mode Selection

**MATLAB Monte Carlo simulation of OOK/BPSK adaptation under changing ambient waveforms and interference.**

> **Project status:** simulation prototype for learning and evaluation. Results are model-based and are not a hardware measurement or a validated publication claim.

## Overview

Ambient backscatter communicates by changing how a tag reflects an existing radio signal. This project models a reader that selects the tag's modulation mode from pilot observations:

- **OOK** is selected when its calibrated risk score is within the configured threshold.
- **BPSK** is used as a fallback when OOK risk is high or a signal-shift monitor raises an alarm.
- After an alarm, the controller stays in BPSK until it observes the configured number of consecutive safe packets.

The study asks how this policy affects packet reliability, energy-per-correct-bit estimates, and mode-switching frequency compared with fixed-mode baselines.

## Simulation workflow

```text
Ambient waveform + channel + interference
                  |
           Pilot observation
                  |
     Risk score + shift monitor
                  |
         OOK or BPSK selection
                  |
      Packet decoding and metrics
```

The reader is assumed to have a synchronized reference copy of the ambient waveform and a way to communicate the selected mode to the tag.

## Included scenarios

**Ambient waveforms:** constant-envelope phase source, single-carrier QPSK, OFDM QPSK, and OFDM 16-QAM.

**Interference:** clean, tone, impulsive, burst, chirp, wideband, and mixed cases. The full profile uses all listed cases; the quick profile uses clean, burst, and chirp.

**Comparisons:** fixed OOK, fixed BPSK, direct risk-based selection, and the shift-aware controller.

## Run in MATLAB

1. Open `matlab/Phase1_Ambient_Backscatter_RiskBudget.m`.
2. Run the script.
3. Review the command-window calibration summary, generated figure, and `Phase1_results.csv`.

The script uses base MATLAB functions. It sets a fixed random seed for repeatable runs with the same MATLAB behavior and configuration.

### Runtime profiles

The default is `quick`, intended for a faster workflow check:

- 4 SNR points
- 3 test-interference cases
- 40 test packets per condition

For the longer sweep, edit `cfg.runMode = 'full'` in the configuration section:

- 7 SNR points
- 7 test-interference cases
- 120 test packets per condition

The full profile is still a finite simulation; increase packet counts and repeat across seeds before drawing strong statistical conclusions.

## Configuration and metrics

The configuration section includes the SNR grid, BER limit, packet-risk budget, calibration confidence, interference level, and illustrative tag-energy values. Both the packet BER limit and target packet-violation budget default to 5%.

The CSV reports packet-violation rates and confidence bounds for the shift-aware policy, energy per correctly decoded bit, shift-alarm rate, and mode switches per 1,000 packets.

The plot displays packet-violation rate under held-out burst interference. A small plotting floor is used for log-scale display when a run observes zero violations; that floor is not a measured nonzero rate.

## Method and limits

The OOK threshold is selected from a finite candidate set using simultaneous one-sided Clopper-Pearson binomial bounds with a Bonferroni adjustment. This is **not conformal prediction**. The risk bound applies only under the stated in-distribution calibration/test exchangeability assumption. Held-out interference-shift cases are empirical stress tests and do not inherit that guarantee.

The channel, interference, synchronized reader reference, mode feedback, and normalized energy model are simulation assumptions. Energy values are illustrative and are not hardware measurements. In some low-SNR cases, even the BPSK fallback may exceed the target packet-violation rate. Treat results as preliminary until the model is validated against analytical results, repeated Monte Carlo runs, and/or hardware data.

## Repository layout

```text
matlab/
  Phase1_Ambient_Backscatter_RiskBudget.m
docs/
  PROJECT_OVERVIEW.md
```
