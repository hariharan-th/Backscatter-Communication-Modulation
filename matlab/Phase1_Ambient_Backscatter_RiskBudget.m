%% Phase 1: Risk-budgeted OOK/BPSK ambient backscatter
% Base-MATLAB Monte Carlo study with selectable ambient-source waveforms.
%
% System model:
%   ambient source -> tag load modulation -> reader
% The reader is assumed to have a synchronized reference copy of the ambient
% waveform and to cancel the direct path imperfectly. It uses an OOK pilot
% preamble to estimate the two received states, then sends a one-bit mode
% selection to the tag for the payload. The control-bit energy is counted.
%
% The risk selector uses simultaneous one-sided binomial confidence bounds
% over a finite threshold grid. This is NOT conformal prediction. Its risk
% bound applies only when calibration and in-distribution test packets are
% exchangeable. The held-out interference runs are stress tests; no formal
% guarantee is claimed under those shifts.
%
% Run this script in MATLAB. It uses base MATLAB functions only.

clear; clc; close all;
rng(20261218, 'twister');

%% Configuration
cfg.samplesPerTagSymbol = 80;        % 64-sample OFDM symbol + 16-sample CP
cfg.fftLength = 64;
cfg.cpLength = 16;
cfg.numPilotSymbols = 48;
cfg.numPayloadBits = 256;
cfg.berLimit = 0.05;                 % Packet violation if BER exceeds this
cfg.riskBudget = 0.05;               % Target packet-violation probability
cfg.calibrationConfidence = 0.95;
cfg.numRiskThresholds = 21;
cfg.oodQuantile = 0.99;
cfg.safePacketsToRelease = 5;
cfg.modeControlEnergy = 0.02;        % Normalized energy per mode-control bit
cfg.tagEnergyOOK = 0.60;             % Illustrative normalized energy/symbol
cfg.tagEnergyBPSK = 1.00;            % Sensitivity analysis is needed for claims
cfg.gammaOOK = [0.10 0.70];          % Two reflection states
cfg.gammaBPSK = 0.45 * [-1 1];       % Two phase states, equal magnitude
cfg.directCancellationError = 0.04;  % Residual direct-path fraction
cfg.interferenceToBackscatterDb = [-8 0]; % Calibration severity range
cfg.runMode = 'quick';                % Set to 'full' for paper-scale sweeps

if strcmpi(cfg.runMode,'full')
    cfg.snrSweepDb = [-14 -10 -6 -2 2 6 8];
    cfg.numCalibrationPackets = 800;
    cfg.numTestPackets = 120;
    testInterference = {'clean','tone','impulsive','burst','chirp','wideband','mixed'};
elseif strcmpi(cfg.runMode,'quick')
    cfg.snrSweepDb = [-14 -6 2 8];
    cfg.numCalibrationPackets = 400;
    cfg.numTestPackets = 40;
    testInterference = {'clean','burst','chirp'};
else
    error('cfg.runMode must be either ''quick'' or ''full''.');
end

sourceNames = {'CE phase source', 'Single-carrier QPSK', ...
    'OFDM QPSK', 'OFDM 16-QAM'};
calibrationInterference = {'clean', 'tone', 'impulsive'};

%% Calibrate one policy per ambient-source waveform
policies = cell(size(sourceNames));
for s = 1:numel(sourceNames)
    fprintf('Calibrating source: %s\n', sourceNames{s});
    policies{s} = calibratePolicy(cfg, sourceNames{s}, calibrationInterference);
    fprintf('  selected OOK risk-score limit: %.5g\n', policies{s}.riskThreshold);
    fprintf('  calibration feasible with BPSK fallback: %d\n', policies{s}.feasible);
    fprintf('  OOD distance limit: %.4f\n', policies{s}.oodThreshold);
end

%% Test fixed, direct-risk, and shift-aware controllers
numRows = numel(sourceNames) * numel(testInterference) * numel(cfg.snrSweepDb);
Source = strings(numRows,1);
Interference = strings(numRows,1);
SNR_dB = zeros(numRows,1);
FixedOOKViolation = zeros(numRows,1);
FixedBPSKViolation = zeros(numRows,1);
DirectViolation = zeros(numRows,1);
ShiftAwareViolation = zeros(numRows,1);
ShiftAwareViolationLower95 = zeros(numRows,1);
ShiftAwareViolationUpper95 = zeros(numRows,1);
FixedOOKEnergyPerCorrectBit = zeros(numRows,1);
FixedBPSKEnergyPerCorrectBit = zeros(numRows,1);
DirectEnergyPerCorrectBit = zeros(numRows,1);
ShiftAwareEnergyPerCorrectBit = zeros(numRows,1);
OODAlarmRate = zeros(numRows,1);
SwitchesPer1000 = zeros(numRows,1);

row = 0;
for s = 1:numel(sourceNames)
    policy = policies{s};
    for q = 1:numel(testInterference)
        for k = 1:numel(cfg.snrSweepDb)
            row = row + 1;
            intName = testInterference{q};
            snrDb = cfg.snrSweepDb(k);
            stats = evaluateCondition(cfg, sourceNames{s}, intName, snrDb, ...
                cfg.numTestPackets, policy);
            Source(row) = string(sourceNames{s});
            Interference(row) = string(intName);
            SNR_dB(row) = snrDb;
            FixedOOKViolation(row) = stats.fixedOOKViolation;
            FixedBPSKViolation(row) = stats.fixedBPSKViolation;
            DirectViolation(row) = stats.directViolation;
            ShiftAwareViolation(row) = stats.shiftAwareViolation;
            ShiftAwareViolationLower95(row) = stats.shiftAwareViolationLower95;
            ShiftAwareViolationUpper95(row) = stats.shiftAwareViolationUpper95;
            FixedOOKEnergyPerCorrectBit(row) = stats.fixedOOKEnergy;
            FixedBPSKEnergyPerCorrectBit(row) = stats.fixedBPSKEnergy;
            DirectEnergyPerCorrectBit(row) = stats.directEnergy;
            ShiftAwareEnergyPerCorrectBit(row) = stats.shiftAwareEnergy;
            OODAlarmRate(row) = stats.oodAlarmRate;
            SwitchesPer1000(row) = stats.switchesPer1000;
        end
    end
end
results = table(Source, Interference, SNR_dB, FixedOOKViolation, ...
    FixedBPSKViolation, DirectViolation, ShiftAwareViolation, ...
    ShiftAwareViolationLower95, ShiftAwareViolationUpper95, ...
    FixedOOKEnergyPerCorrectBit, FixedBPSKEnergyPerCorrectBit, ...
    DirectEnergyPerCorrectBit, ShiftAwareEnergyPerCorrectBit, ...
    OODAlarmRate, SwitchesPer1000);

fprintf('\nSelected results (all conditions are in the results table):\n');
disp(results(1:min(12,height(results)),:));

%% Plot packet-violation rate for held-out burst interference
figure('Color','w','Name','Phase 1: burst-interference risk');
for s = 1:numel(sourceNames)
    subplot(2,2,s);
    idx = Source == string(sourceNames{s}) & Interference == "burst";
    [x, order] = sort(SNR_dB(idx));
    yOOK = FixedOOKViolation(idx); yOOK = yOOK(order);
    yBPSK = FixedBPSKViolation(idx); yBPSK = yBPSK(order);
    yDirect = DirectViolation(idx); yDirect = yDirect(order);
    ySafe = ShiftAwareViolation(idx); ySafe = ySafe(order);
    semilogy(x, max(yOOK,0.5/cfg.numTestPackets), 'o-', 'LineWidth',1.2); hold on;
    semilogy(x, max(yBPSK,0.5/cfg.numTestPackets), 's-', 'LineWidth',1.2);
    semilogy(x, max(yDirect,0.5/cfg.numTestPackets), 'd--', 'LineWidth',1.2);
    semilogy(x, max(ySafe,0.5/cfg.numTestPackets), '^-', 'LineWidth',1.5);
    yline(cfg.riskBudget, ':k', 'Risk budget');
    grid on; xlabel('SNR (dB)'); ylabel('Packet violation rate');
    title(sourceNames{s},'Interpreter','none');
    if s == 1
        legend('Fixed OOK','Fixed BPSK','Direct risk rule', ...
            'Shift-aware controller','Location','southwest');
    end
end

%% Save summary for later analysis
outFile = fullfile(fileparts(mfilename('fullpath')),'Phase1_results.csv');
writetable(results,outFile);
fprintf('\nWrote results to: %s\n',outFile);
fprintf(['Energy values are normalized illustrative inputs. Replace them with a ', ...
    'tag-specific energy model before making energy claims.\n']);
fprintf(['The risk bound is for the calibrated in-distribution mixture only; ', ...
    'shift-test rates are empirical.\n']);

%% Local functions
function policy = calibratePolicy(cfg, sourceName, intTypes)
% Calibrate an OOK threshold using simultaneous exact upper confidence bounds.
% Bonferroni correction permits selection among the candidate thresholds.
    n = cfg.numCalibrationPackets;
    scores = zeros(n,1);
    features = zeros(n,5);
    violationOOK = false(n,1);
    violationBPSK = false(n,1);
    for i = 1:n
        snrDb = cfg.snrSweepDb(randi(numel(cfg.snrSweepDb)));
        intName = intTypes{randi(numel(intTypes))};
        scenario = makeScenario(cfg, sourceName, intName, snrDb);
        [score, f] = measurePilot(cfg, scenario);
        [berOOK, berBPSK] = evaluateModes(cfg, scenario);
        scores(i) = score;
        features(i,:) = f;
        violationOOK(i) = berOOK > cfg.berLimit;
        violationBPSK(i) = berBPSK > cfg.berLimit;
    end

    % Predeclare the policy grid so calibration outcomes do not also choose
    % the candidate thresholds. Bonferroni correction then covers selection.
    thresholds = [-Inf; logspace(-3,1,cfg.numRiskThresholds-1).'];
    nPolicies = numel(thresholds);
    alphaPerPolicy = (1-cfg.calibrationConfidence)/nPolicies;
    selected = -Inf;
    feasible = false;
    selectedBound = binomialUpperBound(sum(violationBPSK),n,alphaPerPolicy);

    % -Inf is always-BPSK fallback; scan progressively more permissive OOK rules.
    for j = 1:nPolicies
        tau = thresholds(j);
        useOOK = scores <= tau;
        loss = (useOOK & violationOOK) | (~useOOK & violationBPSK);
        upper = binomialUpperBound(sum(loss),n,alphaPerPolicy);
        if upper <= cfg.riskBudget
            selected = tau;
            selectedBound = upper;
            feasible = true;
        end
    end

    % Split feature data: fit the OOD model on one half and calibrate its
    % in-distribution alarm threshold on the independent second half.
    nFit = floor(n/2);
    featMean = mean(features(1:nFit,:),1);
    featCov = cov(features(1:nFit,:),1);
    ridge = 1e-6 * max(1,trace(featCov)/size(featCov,1));
    featCov = featCov + ridge*eye(size(featCov));
    invCov = inv(featCov);
    oodCalibrationScores = mahalanobisRows(features(nFit+1:end,:),featMean,invCov);
    oodRank = ceil((numel(oodCalibrationScores)+1)*cfg.oodQuantile);
    if oodRank > numel(oodCalibrationScores)
        oodThreshold = Inf;
    else
        oodCalibrationScores = sort(oodCalibrationScores);
        oodThreshold = oodCalibrationScores(oodRank);
    end

    policy.riskThreshold = selected;
    policy.calibrationRiskUpperBound = selectedBound;
    policy.feasible = feasible;
    policy.featureMean = featMean;
    policy.inverseFeatureCovariance = invCov;
    policy.oodThreshold = oodThreshold;
end

function stats = evaluateCondition(cfg, sourceName, intName, snrDb, nPackets, policy)
    violOOK = false(nPackets,1); violBPSK = false(nPackets,1);
    violDirect = false(nPackets,1); violShift = false(nPackets,1);
    correctOOK = 0; correctBPSK = 0; correctDirect = 0; correctShift = 0;
    energyOOK = 0; energyBPSK = 0; energyDirect = 0; energyShift = 0;
    oodCount = 0; switches = 0; previousMode = 2; safeRun = 0; latched = false;

    for i = 1:nPackets
        scenario = makeScenario(cfg,sourceName,intName,snrDb);
        [score,features] = measurePilot(cfg,scenario);
        [ber0,ber1,goodBits0,goodBits1] = evaluateModes(cfg,scenario);
        violOOK(i) = ber0 > cfg.berLimit;
        violBPSK(i) = ber1 > cfg.berLimit;

        modeDirect = 1 + (score > policy.riskThreshold); % 1=OOK, 2=BPSK
        d = mahalanobisRows(features,policy.featureMean, ...
            policy.inverseFeatureCovariance);
        isOOD = d > policy.oodThreshold;
        oodCount = oodCount + isOOD;

        % Shift-aware latch: immediate BPSK on shift; release after N safe pilots.
        if isOOD
            latched = true; safeRun = 0;
        elseif latched
            if score <= policy.riskThreshold
                safeRun = safeRun + 1;
            else
                safeRun = 0;
            end
            if safeRun >= cfg.safePacketsToRelease
                latched = false; safeRun = 0;
            end
        end
        modeShift = modeDirect;
        if isOOD || latched
            modeShift = 2;
        end
        if modeShift ~= previousMode
            switches = switches + 1;
        end
        previousMode = modeShift;

        violDirect(i) = (modeDirect==1 && violOOK(i)) || (modeDirect==2 && violBPSK(i));
        violShift(i) = (modeShift==1 && violOOK(i)) || (modeShift==2 && violBPSK(i));
        correctOOK = correctOOK + goodBits0;
        correctBPSK = correctBPSK + goodBits1;
        correctDirect = correctDirect + (modeDirect==1)*goodBits0 + (modeDirect==2)*goodBits1;
        correctShift = correctShift + (modeShift==1)*goodBits0 + (modeShift==2)*goodBits1;
        energyOOK = energyOOK + cfg.tagEnergyOOK*cfg.numPayloadBits + cfg.modeControlEnergy;
        energyBPSK = energyBPSK + cfg.tagEnergyBPSK*cfg.numPayloadBits + cfg.modeControlEnergy;
        energyDirect = energyDirect + modeEnergy(cfg,modeDirect);
        energyShift = energyShift + modeEnergy(cfg,modeShift);
    end

    stats.fixedOOKViolation = mean(violOOK);
    stats.fixedBPSKViolation = mean(violBPSK);
    stats.directViolation = mean(violDirect);
    stats.shiftAwareViolation = mean(violShift);
    nShiftViolations = sum(violShift);
    stats.shiftAwareViolationLower95 = 1-binomialUpperBound( ...
        nPackets-nShiftViolations,nPackets,0.025);
    stats.shiftAwareViolationUpper95 = binomialUpperBound( ...
        nShiftViolations,nPackets,0.025);
    stats.fixedOOKEnergy = energyOOK/max(correctOOK,1);
    stats.fixedBPSKEnergy = energyBPSK/max(correctBPSK,1);
    stats.directEnergy = energyDirect/max(correctDirect,1);
    stats.shiftAwareEnergy = energyShift/max(correctShift,1);
    stats.oodAlarmRate = oodCount/nPackets;
    stats.switchesPer1000 = 1000*switches/nPackets;
end

function e = modeEnergy(cfg,mode)
    if mode == 1
        e = cfg.tagEnergyOOK*cfg.numPayloadBits + cfg.modeControlEnergy;
    else
        e = cfg.tagEnergyBPSK*cfg.numPayloadBits + cfg.modeControlEnergy;
    end
end

function scenario = makeScenario(cfg,sourceName,intName,snrDb)
    nSymbols = cfg.numPilotSymbols + cfg.numPayloadBits;
    s = ambientSource(sourceName,cfg.samplesPerTagSymbol,nSymbols,cfg);
    hd = [(randn+1i*randn)/sqrt(2), 0.28*(randn+1i*randn)/sqrt(2)];
    hb = 0.35*[(randn+1i*randn)/sqrt(2), 0.30*(randn+1i*randn)/sqrt(2)];
    hdError = cfg.directCancellationError .* max(abs(hd),eps) .* ...
        [(randn+1i*randn)/sqrt(2), (randn+1i*randn)/sqrt(2)];
    hdEstimate = hd + hdError;
    residualDirect = hd - hdEstimate;
    refPower = sum(abs(hb).^2)*mean(abs(cfg.gammaBPSK).^2)* ...
        mean(abs(s(:)).^2);
    noisePower = refPower/(10^(snrDb/10));
    noise = sqrt(noisePower/2)*(randn(size(s))+1i*randn(size(s)));
    intRatioDb = cfg.interferenceToBackscatterDb(1) + ...
        rand*diff(cfg.interferenceToBackscatterDb);
    intPower = refPower*10^(intRatioDb/10);
    interference = makeInterference(intName,size(s),intPower,cfg.samplesPerTagSymbol);
    scenario.source = s;
    scenario.hb = hb;
    scenario.residualDirect = residualDirect;
    scenario.noise = noise;
    scenario.interference = interference;
    scenario.snrDb = snrDb;
    scenario.pilotBits = repmat([0;1],ceil(cfg.numPilotSymbols/2),1);
    scenario.pilotBits = scenario.pilotBits(1:cfg.numPilotSymbols);
    scenario.dataBits = randi([0 1],cfg.numPayloadBits,1);
end

function s = ambientSource(name,samplesPerSymbol,nSymbols,cfg)
    switch name
        case 'CE phase source'
            n = samplesPerSymbol*nSymbols;
            phase = cumsum(0.18*randn(n,1));
            s = reshape(exp(1i*phase),samplesPerSymbol,nSymbols);
        case 'Single-carrier QPSK'
            i = 2*randi([0 1],samplesPerSymbol,nSymbols)-1;
            q = 2*randi([0 1],samplesPerSymbol,nSymbols)-1;
            s = (i+1i*q)/sqrt(2);
        case {'OFDM QPSK','OFDM 16-QAM'}
            nfft = cfg.fftLength; ncp = cfg.cpLength;
            if samplesPerSymbol ~= nfft+ncp
                error('samplesPerTagSymbol must equal FFT length plus CP.');
            end
            if strcmp(name,'OFDM QPSK')
                i = 2*randi([0 1],nfft,nSymbols)-1;
                q = 2*randi([0 1],nfft,nSymbols)-1;
                X = (i+1i*q)/sqrt(2);
            else
                levelsI = 2*randi([0 3],nfft,nSymbols)-3;
                levelsQ = 2*randi([0 3],nfft,nSymbols)-3;
                X = (levelsI+1i*levelsQ)/sqrt(10);
            end
            useful = ifft(X,nfft,1)*sqrt(nfft);
            s = [useful(end-ncp+1:end,:); useful];
        otherwise
            error('Unknown ambient source: %s',name);
    end
    s = s/sqrt(mean(abs(s(:)).^2)+eps); % Equalize average incident power
end

function interference = makeInterference(name,sz,power,samplesPerSymbol)
    n = prod(sz);
    t = (0:n-1).';
    switch name
        case 'clean'
            interference = complex(zeros(sz));
        case 'tone'
            freq = 0.07 + 0.31*rand;
            phase = 2*pi*rand;
            x = exp(1i*(2*pi*freq*t+phase));
            interference = reshape(sqrt(power)*x,sz);
        case 'impulsive'
            mask = rand(n,1) < 0.025;
            x = mask.*(randn(n,1)+1i*randn(n,1))/sqrt(2);
            x = x/sqrt(mean(abs(x).^2)+eps)*sqrt(power);
            interference = reshape(x,sz);
        case 'burst'
            x = complex(zeros(n,1));
            nBurst = max(samplesPerSymbol,round(0.22*n));
            start = randi(max(1,n-nBurst+1));
            x(start:start+nBurst-1) = (randn(nBurst,1)+1i*randn(nBurst,1))/sqrt(2);
            x = x/sqrt(mean(abs(x).^2)+eps)*sqrt(power);
            interference = reshape(x,sz);
        case 'chirp'
            u = (0:n-1)'/max(n-1,1);
            phase = 2*pi*(0.02*t + 0.35*u.*t);
            interference = reshape(sqrt(power)*exp(1i*phase),sz);
        case 'wideband'
            x = randn(n,1)+1i*randn(n,1);
            x = x/sqrt(mean(abs(x).^2)+eps)*sqrt(power);
            interference = reshape(x,sz);
        case 'mixed'
            x1 = sqrt(power/2)*exp(1i*(2*pi*(0.11*t)+2*pi*rand));
            mask = rand(n,1)<0.04;
            x2 = mask.*(randn(n,1)+1i*randn(n,1))/sqrt(2);
            x = x1+x2;
            x = x/sqrt(mean(abs(x).^2)+eps)*sqrt(power);
            interference = reshape(x,sz);
        otherwise
            error('Unknown interference type: %s',name);
    end
end

function [score,features] = measurePilot(cfg,scenario)
    nPilot = cfg.numPilotSymbols;
    gamma = reshape(cfg.gammaOOK(scenario.pilotBits+1),1,[]);
    gammaMatrix = repmat(gamma,cfg.samplesPerTagSymbol,1);
    sPilot = scenario.source(:,1:nPilot);
    pilotInterference = scenario.interference(:,1:nPilot);
    pilotNoise = scenario.noise(:,1:nPilot);
    tagPath = filter(scenario.hb,1,gammaMatrix(:).*sPilot(:));
    residualPath = filter(scenario.residualDirect,1,sPilot(:));
    r = reshape(tagPath+residualPath+pilotInterference(:)+pilotNoise(:), ...
        size(sPilot));
    z = projectSymbols(r,sPilot,cfg.samplesPerTagSymbol);
    b0 = scenario.pilotBits==0; b1 = ~b0;
    % The pilot-state residual is the reader's disturbance estimate.
    pilotZ = z(1:nPilot);
    mu0 = mean(pilotZ(b0.'));
    mu1 = mean(pilotZ(b1.'));
    fitted = mu0*double(b0.') + mu1*double(b1.');
    residual = pilotZ(:)-fitted(:);
    residualPower = mean(abs(residual).^2)+1e-12;
    stateGap = abs(mu1-mu0)+1e-12;
    score = sqrt(residualPower)/stateGap;
    kurt = mean(abs(residual).^4)/(residualPower^2);
    lag = abs(sum(conj(residual(1:end-1)).*residual(2:end))) / ...
        (sum(abs(residual(1:end-1)).^2)+1e-12);
    peakRatio = max(abs(residual).^2)/residualPower;
    features = [log(residualPower),log(kurt+1e-12), ...
        log(lag+1e-12),log(peakRatio+1e-12),log(stateGap)];
end

function [berOOK,berBPSK,goodOOK,goodBPSK] = evaluateModes(cfg,scenario)
    % Generate payload observations for both counterfactual modes using the
    % same ambient waveform, channel, noise, and interference realization.
    nPilot = cfg.numPilotSymbols;
    nData = cfg.numPayloadBits;
    gPilot = reshape(cfg.gammaOOK(scenario.pilotBits+1),1,[]);
    gammaPilot = repmat(gPilot,cfg.samplesPerTagSymbol,1);
    sPilot = scenario.source(:,1:nPilot);
    pilotTagSignal = gammaPilot.*sPilot;
    pilotInterference = scenario.interference(:,1:nPilot);
    pilotNoise = scenario.noise(:,1:nPilot);
    rPilotVector = filter(scenario.hb,1,pilotTagSignal(:)) + ...
        filter(scenario.residualDirect,1,sPilot(:)) + ...
        pilotInterference(:) + pilotNoise(:);
    [~,backChannelState] = filter(scenario.hb,1,pilotTagSignal(:));
    [~,directResidualState] = filter(scenario.residualDirect,1,sPilot(:));
    rPilot = reshape(rPilotVector,size(sPilot));
    zPilot = projectSymbols(rPilot,scenario.source(:,1:nPilot),cfg.samplesPerTagSymbol);
    bit0 = scenario.pilotBits==0; bit1 = ~bit0;
    mu0 = mean(zPilot(bit0.')); mu1 = mean(zPilot(bit1.'));
    hBackHat = (mu1-mu0)/(cfg.gammaOOK(2)-cfg.gammaOOK(1));
    offsetHat = mu0-hBackHat*cfg.gammaOOK(1);

    bits = scenario.dataBits;
    sourceData = scenario.source(:,nPilot+1:nPilot+nData);
    dataInterference = scenario.interference(:,nPilot+1:nPilot+nData);
    dataNoise = scenario.noise(:,nPilot+1:nPilot+nData);
    commonDirect = filter(scenario.residualDirect,1,sourceData(:),directResidualState);
    common = commonDirect + dataInterference(:) + dataNoise(:);

    gOOK = reshape(cfg.gammaOOK(bits+1),1,[]);
    tagOOK = repmat(gOOK,cfg.samplesPerTagSymbol,1).*sourceData;
    filteredOOK = filter(scenario.hb,1,tagOOK(:),backChannelState);
    rOOK = reshape(filteredOOK+common,size(sourceData));
    zOOK = projectSymbols(rOOK,sourceData,cfg.samplesPerTagSymbol);
    cOOK0 = offsetHat+hBackHat*cfg.gammaOOK(1);
    cOOK1 = offsetHat+hBackHat*cfg.gammaOOK(2);
    decOOK = abs(zOOK-cOOK1) < abs(zOOK-cOOK0);

    gBPSK = reshape(cfg.gammaBPSK(bits+1),1,[]);
    tagBPSK = repmat(gBPSK,cfg.samplesPerTagSymbol,1).*sourceData;
    filteredBPSK = filter(scenario.hb,1,tagBPSK(:),backChannelState);
    rBPSK = reshape(filteredBPSK+common,size(sourceData));
    zBPSK = projectSymbols(rBPSK,sourceData,cfg.samplesPerTagSymbol);
    cBPSK0 = offsetHat+hBackHat*cfg.gammaBPSK(1);
    cBPSK1 = offsetHat+hBackHat*cfg.gammaBPSK(2);
    decBPSK = abs(zBPSK-cBPSK1) < abs(zBPSK-cBPSK0);

    berOOK = mean(decOOK(:) ~= bits(:));
    berBPSK = mean(decBPSK(:) ~= bits(:));
    goodOOK = sum(decOOK(:) == bits(:));
    goodBPSK = sum(decBPSK(:) == bits(:));
end

function z = projectSymbols(r,s,samplesPerSymbol)
    denom = sum(abs(s).^2,1)+1e-12;
    z = sum(conj(s).*r,1)./denom;
    if size(r,2)*samplesPerSymbol ~= numel(r)
        error('Unexpected symbol matrix shape.');
    end
end

function d = mahalanobisRows(X,mu,invCov)
    delta = X-mu;
    d = sqrt(max(0,sum((delta*invCov).*delta,2)));
end

function q = empiricalQuantiles(x,p)
    x = sort(x(:));
    q = zeros(size(p));
    for i = 1:numel(p)
        idx = min(numel(x),max(1,ceil(p(i)*numel(x))));
        q(i) = x(idx);
    end
end

function upper = binomialUpperBound(v,n,alpha)
% One-sided Clopper-Pearson upper confidence bound using base betainc.
    if v >= n
        upper = 1; return;
    elseif v <= 0
        upper = 1-alpha^(1/n); return;
    end
    a = v+1; b = n-v;
    lo = 0; hi = 1;
    for k = 1:60
        mid = (lo+hi)/2;
        if betainc(mid,a,b) < 1-alpha
            lo = mid;
        else
            hi = mid;
        end
    end
    upper = (lo+hi)/2;
end

