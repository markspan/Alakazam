classdef SpectralMeasureBandTest < matlab.unittest.TestCase
%SPECTRALMEASUREBANDTEST  Bands ("lo .. hi") and data-read fundamentals
%   (peak(), cog()) in SpectralMeasure and spectralFreqSpecs.
%
%   The fixtures are cosines whose phase is drawn afresh on every trial:
%   alpha as it is, not locked to the event. Their evoked power averages
%   towards zero, while their induced power stays A^2/2, so the band
%   integral of the induced PSD is the check on its calibration.
%
%   Run with: runtests('tests/SpectralMeasureBandTest.m').

    methods (TestClassSetup)
        function addSourceToPath(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            for folder = {fullfile('Transformations', 'SpectralMeasure'), ...
                    fullfile('Transformations', 'Measure'), 'Transformations', 'Support', 'Reports'}
                testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                    fullfile(root, 'src', folder{1})));
            end
        end
    end

    methods (Test)
        % ----------------------------------------------------- the parser
        function aBandRowGivesItsCentreAndEdges(testCase)
            [hz, ~, bands] = spectralFreqSpecs({'8 .. 12', 'f1', 'f1-2..f1+2'}, 'let f1 = 10');
            testCase.verifyEqual(hz, [10 10 10]);
            testCase.verifyEqual(bands, [8 12; NaN NaN; 8 12]);
        end

        function aBandMustRunUpwards(testCase)
            testCase.verifyError(@() spectralFreqSpecs({'12 .. 8'}, ''), 'Alakazam:SpectralMeasure');
            testCase.verifyError(@() spectralFreqSpecs({'8 .. 10 .. 12'}, ''), 'Alakazam:SpectralMeasure');
        end

        function withoutDataAPeakStandsAtTheMiddleOfItsRange(testCase)
            hz = spectralFreqSpecs({'iaf', 'c'}, sprintf('let iaf = peak(7, 13, Oz)\nlet c = COG(8, 12)'));
            testCase.verifyEqual(hz, [10 10]);
        end

        function thePeakFinderIsAskedWithTheRangeAndChannels(testCase)
            calls = containers.Map('KeyType', 'double', 'ValueType', 'any');
            finder = @(varargin) recordCall(calls, varargin);
            testCase.verifyError(@() spectralFreqSpecs({'1'}, 'let iaf = peak(f0-3, f0+3, O1)', finder), ...
                'Alakazam:SpectralMeasure', 'f0 is not declared, so the limits cannot be read.');
            [hz, ~, bands] = spectralFreqSpecs({'iaf', 'iaf-2 .. iaf+2'}, ...
                sprintf('let f0 = 10\nlet iaf = peak(f0-3, f0+3, O1, O2)'), finder);
            testCase.verifyEqual(hz, [10.4 10.4], 'AbsTol', 1e-12);
            testCase.verifyEqual(bands(2, :), [8.4 12.4], 'AbsTol', 1e-12);
            testCase.verifyEqual(calls(calls.Count), {'peak', 7, 13, 'O1, O2', 'iaf', struct('above', [], 'bins', {{}})});
            spectralFreqSpecs({'iaf'}, 'let iaf = peak(7, 13, O1, O2, above = 2*1.5)', finder);
            testCase.verifyEqual(calls(calls.Count), {'peak', 7, 13, 'O1, O2', 'iaf', struct('above', 3, 'bins', {{}})});
            spectralFreqSpecs({'iaf'}, 'let iaf = peak(7, 13, O1 O2, bins Rest "Eyes closed", above 2)', finder);
            testCase.verifyEqual(calls(calls.Count), {'peak', 7, 13, 'O1 O2', 'iaf', ...
                struct('above', 2, 'bins', {{'Rest', 'Eyes closed'}})}, 'Options in any order, labels quoted when they hold a space.');
        end

        function aMissingPeakMakesItsRowsMissingNotAnError(testCase)
            [hz, funds, bands] = spectralFreqSpecs({'iaf-2 .. iaf+2', 'twice', '10'}, ...
                sprintf('let iaf = peak(7, 13, Oz)\nlet twice = 2*iaf'), @(varargin) NaN);
            testCase.verifyTrue(all(isnan(hz(1:2))));
            testCase.verifyEqual(hz(3), 10);
            testCase.verifyTrue(all(isnan(bands(1, :))));
            testCase.verifyTrue(isnan(funds('twice')));
        end

        function aThresholdBelongsToPeakAndIsPositive(testCase)
            testCase.verifyError(@() spectralFreqSpecs({'c'}, 'let c = cog(7, 13, Oz, above 2)'), ...
                'Alakazam:SpectralMeasure');
            testCase.verifyError(@() spectralFreqSpecs({'p'}, 'let p = peak(7, 13, Oz, above 0)'), ...
                'Alakazam:SpectralMeasure');
        end

        function anyOtherNonFiniteValueIsStillAnError(testCase)
            testCase.verifyError(@() spectralFreqSpecs({'1/0'}, ''), 'Alakazam:SpectralMeasure');
        end

        % ------------------------------------------------ the measurement
        function inducedBandPowerIsCalibratedAndEvokedIsNotReported(testCase)
            A = 2;
            EEG = alphaFixture(10, A, 1);
            m = runRows(EEG, {bandRow('alpha', '8 .. 12', 'O1')}, '');
            % A^2/2 lies inside the band; the band's mean PSD times its width.
            testCase.verifyEqual(m{1}.inducedPower * 4, [1 1] * A^2 / 2, 'RelTol', 0.05);
            testCase.verifyEqual(m{1}.band, [8 12]);
            testCase.verifyTrue(all(isnan(m{1}.power(:))) && all(isnan(m{1}.snr(:))));
        end

        function multitaperKeepsTheSameCalibration(testCase)
            EEG = alphaFixture(10, 2, 1);
            m = runRows(EEG, {bandRow('alpha', '8 .. 12', 'O1')}, '', 'Multitaper');
            testCase.verifyEqual(m{1}.inducedPower * 4, [2 2], 'RelTol', 0.05);
        end

        function aPoolAveragesItsMembersPowers(testCase)
            % O1 and O2 carry the same rhythm in opposite phase: their mean
            % waveform is zero, their mean power is not.
            EEG = alphaFixture(10, 2, 1);
            EEG.data(2, :, :) = -EEG.data(1, :, :);
            m = runRows(EEG, {bandRow('alpha', '8 .. 12', '{O1 O2}')}, '');
            testCase.verifyEqual(m{1}.inducedPower * 4, [2 2], 'RelTol', 0.05);
        end

        function eachDatasetFindsItsOwnPeak(testCase)
            rows = {bandRow('alpha', 'iaf-2 .. iaf+2', 'O1'), bandRow('iafRow', 'iaf', 'O1')};
            fund = 'let iaf = peak(7, 13, O1 O2)';
            for f0 = [9.2, 11.1]
                [m, EEG] = runRows(alphaFixture(f0, 2, 1), rows, fund);
                % A pure tone is no Gaussian in log power (its Hann side lobes
                % are fitted too and pull the centre by about 0.1 Hz); real
                % alpha is a band, see realisticAlphaIsFoundWithoutBias.
                testCase.verifyEqual(m{1}.band, f0 + [-2 2], 'AbsTol', 0.15);
                testCase.verifyEqual(m{2}.freq, m{1}.freq, 'AbsTol', 1e-12);
                testCase.verifyEqual(EEG.etc.alz.spectralMeasure.fundamentalsHz.iaf, m{1}.freq);
                testCase.verifyEqual(EEG.etc.alz.spectralMeasure.peaks(1).name, 'iaf');
            end
        end

        function realisticAlphaIsFoundWithoutBias(testCase)
            % Alpha as a resonance about 1.5 Hz wide (an AR(2) process) over 1/f
            % noise, as in EEG, at frequencies across the range.
            srate = 250; nsamp = 1250; nT = 40;
            errs = [];
            for f0 = [8.3 10.0 11.6]
                rng(2);
                rho = exp(-pi * 1.5 / srate);
                a = [1, -2 * rho * cos(2 * pi * f0 / srate), rho ^ 2];
                data = zeros(2, nsamp, nT);
                for tr = 1:nT
                    for ch = 1:2
                        alpha = filter(1, a, randn(1, nsamp + 500));
                        data(ch, :, tr) = 0.15 * alpha(501:end) + filter(1, [1 -0.95], randn(1, nsamp));
                    end
                end
                r = fitPeakFrequency(data, srate, [7 13]);
                errs(end + 1) = r.hz - f0; %#ok<AGROW>
                testCase.verifyGreaterThan(r.r2, 0.98, 'The model must describe the spectrum.');
            end
            testCase.verifyLessThan(max(abs(errs)), 0.15);
            testCase.verifyLessThan(abs(mean(errs)), 0.06, 'No systematic shift.');
        end

        function centreOfGravityOfASymmetricPeakIsThePeak(testCase)
            EEG = alphaFixture(10, 2, 1);
            [~, out] = runRows(EEG, {bandRow('alpha', 'c-1 .. c+1', 'O1')}, 'let c = cog(8, 12, O1)');
            testCase.verifyEqual(out.etc.alz.spectralMeasure.fundamentalsHz.c, 10, 'AbsTol', 0.1);
        end

        function withoutAPeakTheMiddleOfTheRangeIsUsed(testCase)
            EEG = alphaFixture(10.6, 2, 1);
            EEG.data(3, :, :) = 0;   % Fz: flat, so no peak at all
            rows = {bandRow('alpha', 'iaf-2 .. iaf+2', 'O1'), bandRow('tone', 'iaf', 'O1')};
            run = @() runRows(EEG, rows, 'let iaf = peak(7, 13, Fz)');
            testCase.verifyWarning(run, 'Alakazam:SpectralMeasure:noPeak');
            [m, out] = quietly(run);
            testCase.verifyEqual(m{1}.band, [8 12]);
            testCase.verifyEqual(m{2}.freq, 10);
            testCase.verifyTrue(all(isfinite(m{1}.inducedPower(:))));
            testCase.verifyTrue(out.etc.alz.spectralMeasure.peaks(1).fallback);
        end

        function theCentreOfGravityOfNoiseIsNotUsed(testCase)
        %THECENTREOFGRAVITYOFNOISEISNOTUSED  Fz holds noise alone. A weak peak,
        %   1.3 times the background, is still enough for cog(), which asks
        %   for no height.
            rows = {bandRow('tone', 'c', 'O1')};
            run = @() runRows(alphaFixture(10.6, 2, 1), rows, 'let c = cog(7, 11, Fz)');
            testCase.verifyWarning(run, 'Alakazam:SpectralMeasure:noPeak');
            [m, out] = quietly(run);
            testCase.verifyEqual(m{1}.freq, 9);
            testCase.verifyTrue(out.etc.alz.spectralMeasure.peaks(1).fallback);

            weak = @() runRows(alphaFixture(10.6, 0.003, 1, 200), rows, 'let c = cog(7, 13, O1)');
            testCase.verifyWarningFree(weak);
            [~, out] = quietly(weak);
            testCase.verifyFalse(out.etc.alz.spectralMeasure.peaks(1).fallback);
        end

        function aNarrowPeakKeepsSpecparamsNarrowestWidth(testCase)
        %ANARROWPEAKKEEPSSPECPARAMSNARROWESTWIDTH  specparam's
        %   peak_width_limits are twice the SD (its _gauss_std_limits are the
        %   limits / 2), so at the default 0.5 Hz no peak is narrower than an
        %   SD of 0.25 Hz, a full width at half maximum of 0.59 Hz. In 20-s
        %   segments a pure tone is narrower than that.
            srate = 250; n = 20 * srate;
            t = (0:n - 1) / srate;
            rng(5);
            data = 5 * cos(2 * pi * 10 * t) + randn(1, n);
            r = fitPeakFrequency(data, srate, [7 13], struct('segment', 20));
            testCase.verifyEqual(r.hz, 10, 'AbsTol', 0.05);
            testCase.verifyEqual(r.fwhm, 2.355 * 0.25, 'RelTol', 0.02);
        end

        function aBumpInTheNoiseIsNotAPeak(testCase)
            % Fz holds noise alone. Its mean spectrum has small maxima, which a
            % peak has to stand two SD of the flattened spectrum above: none
            % does, whatever the height asked for, so the range's middle is used.
            EEG = alphaFixture(10.6, 2, 1);
            rows = {bandRow('tone', 'iaf', 'O1')};
            for fund = {'let iaf = peak(7, 13, Fz)', 'let iaf = peak(7, 13, Fz, above 1)'}
                [m, out] = quietly(@() runRows(EEG, rows, fund{1}));
                testCase.verifyEqual(m{1}.freq, 10, fund{1});
                testCase.verifyTrue(out.etc.alz.spectralMeasure.peaks(1).fallback, fund{1});
            end
        end

        function theThresholdDecidesForAWeakPeak(testCase)
            % A real peak 1.3 times the background: below the default 1.5, so
            % the range's middle is used; found at its frequency with above 1.2.
            EEG = alphaFixture(10.6, 0.003, 1, 200);
            rows = {bandRow('tone', 'iaf', 'O1')};
            [m, out] = quietly(@() runRows(EEG, rows, 'let iaf = peak(7, 13, O1)'));
            testCase.verifyEqual(m{1}.freq, 10);
            testCase.verifyTrue(out.etc.alz.spectralMeasure.peaks(1).fallback);
            [m, out] = quietly(@() runRows(EEG, rows, 'let iaf = peak(7, 13, O1, above 1.2)'));
            testCase.verifyEqual(m{1}.freq, 10.6, 'AbsTol', 0.15);
            testCase.verifyFalse(out.etc.alz.spectralMeasure.peaks(1).fallback);
        end

        function aPeakFromChosenBinsPlacesTheBandInAll(testCase)
            % Alpha only in bin A's trials: read from A, the band follows it in
            % B too; read from B, which has none, the range's middle is used.
            EEG = alphaFixture(9.4, 2, 1);
            EEG.data(:, :, 31:60) = 0.05 * randn(3, size(EEG.data, 2), 30);
            rows = {bandRow('alpha', 'iaf-1 .. iaf+1', 'O1')};
            [m, out] = quietly(@() runRows(EEG, rows, 'let iaf = peak(7, 13, O1, bins A)'));
            testCase.verifyEqual(m{1}.band, 9.4 + [-1 1], 'AbsTol', 0.1);
            testCase.verifyEqual(out.etc.alz.spectralMeasure.peaks(1).trials, 30);
            testCase.verifyEqual(out.etc.alz.spectralMeasure.peaks(1).bins, {'A'});
            [~, out] = quietly(@() runRows(EEG, rows, 'let iaf = peak(7, 13, O1, bins B)'));
            testCase.verifyTrue(out.etc.alz.spectralMeasure.peaks(1).fallback);
            testCase.verifyError(@() quietly(@() runRows(EEG, rows, 'let iaf = peak(7, 13, O1, bins C)')), ...
                'Alakazam:SpectralMeasure');
        end

        function aRealPeakStandsFarAboveTheBackground(testCase)
            [~, out] = quietly(@() runRows(alphaFixture(10.6, 2, 1), ...
                {bandRow('tone', 'iaf', 'O1')}, 'let iaf = peak(7, 13, O1, above 5)'));
            log = out.etc.alz.spectralMeasure.peaks(1);
            testCase.verifyFalse(log.fallback);
            testCase.verifyGreaterThan(log.height, 5);
            testCase.verifyEqual(log.hz, 10.6, 'AbsTol', 0.06);
            testCase.verifyEqual(log.above, 5);
        end

        function singleFrequencyRowsAreUnchangedBesideABand(testCase)
            EEG = alphaFixture(10, 2, 1);
            alone = runRows(EEG, {bandRow('ten', '10', 'O1')}, '');
            both = runRows(EEG, {bandRow('ten', '10', 'O1'), bandRow('alpha', '8 .. 12', 'O1')}, '');
            testCase.verifyEqual(both{1}.snr, alone{1}.snr, 'A band''s centre must not join the SNR''s excluded neighbours.');
            testCase.verifyEqual(both{1}.power, alone{1}.power);
            testCase.verifyEmpty(both{1}.band);
        end

        function aBandClaimsNoReferenceChannel(testCase)
            % The report describes a coherence estimator for any row that
            % names a reference; a band measures no coherence.
            EEG = alphaFixture(10, 2, 1);
            opts = struct('rows', {{bandRow('alpha', '8 .. 12', 'O1'), bandRow('ten', '10', 'O1')}}, ...
                'fundamentals', '', 'refChannel', 'Fz', 'method', 'Hann', 'tapers', 3, ...
                'snrNeighbours', 10, 'snrGuard', 1, 'coherenceMethod', 'window');
            out = SpectralMeasure(EEG, opts);
            testCase.verifyEmpty(out.spectralMeasures{1}.refChannel);
            testCase.verifyEqual(out.spectralMeasures{2}.refChannel, 'Fz');
        end

        function rowsFromATemplateWork(testCase)
            % A template's rows arrive as a column of structs (jsondecode);
            % with a band among several rows that once indexed out of range.
            EEG = alphaFixture(10, 2, 1);
            rows = jsondecode(jsonencode({bandRow('ten', '10', 'O1'), bandRow('alpha', '8 .. 12', 'O1'), ...
                bandRow('twenty', '20', 'O1')}));
            testCase.assertSize(rows, [3 1]);
            opts = struct('rows', rows, 'fundamentals', '', 'refChannel', '', 'method', 'Hann', ...
                'tapers', 3, 'snrNeighbours', 10, 'snrGuard', 1);
            out = SpectralMeasure(EEG, opts);
            testCase.verifyEqual(out.spectralMeasures{2}.band, [8 12]);
            testCase.verifyTrue(all(isfinite(out.spectralMeasures{1}.snr(:))));
        end

        % --------------------------------------------------------- export
        function theCsvCarriesInducedPowerForABand(testCase)
            [~, EEG] = runRows(alphaFixture(10, 2, 1), ...
                {bandRow('alpha', '8 .. 12', 'O1'), bandRow('ten', '10', 'O1')}, '');
            file = [tempname '.csv'];
            cleanup = onCleanup(@() delete(file));
            entry = struct('subject', 's1', 'datasetType', 'subject', 'group', '', ...
                'person', 's1', 'session', '', 'EEG', EEG);
            exportSpectralCSV(entry, file);
            T = readtable(file, 'TextType', 'string');
            alpha = T(T.frequency_label == "alpha", :);
            testCase.verifyEqual(unique(alpha.measure_type), "induced_power");
            testCase.verifyEqual(unique(alpha.frequency_hz), 10);
            testCase.verifyTrue(all(ismember(["power"; "snr"], T.measure_type(T.frequency_label == "ten"))));
        end
    end
end

% ======================================================================= %
function EEG = alphaFixture(f0, A, seed, nT)
%ALPHAFIXTURE  Three channels (O1, O2, Fz), 2 s epochs at 250 Hz, 60 trials in
%   two bins. O1 and O2 carry a cosine at F0 Hz, amplitude A, in a random phase
%   on every trial; Fz and all three carry a little white noise.
    rng(seed);
    if nargin < 4, nT = 60; end
    srate = 250; nsamp = 500;
    t = (0:nsamp - 1) / srate;
    data = 0.05 * randn(3, nsamp, nT);
    for tr = 1:nT
        wave = A * cos(2 * pi * f0 * t + 2 * pi * rand);
        data(1, :, tr) = data(1, :, tr) + wave;
        data(2, :, tr) = data(2, :, tr) + wave;
    end
    EEG = struct('DataFormat', 'EPOCHED', 'srate', srate, ...
        'chanlocs', struct('labels', {'O1', 'O2', 'Fz'}), 'data', data, ...
        'times', (t - 0.5) * 1000, ...
        'bindesc', struct('index', {1, 2}, 'label', {'A', 'B'}, 'trials', {1:nT/2, nT/2+1:nT}));
end

function varargout = quietly(run)
%QUIETLY  RUN's outputs, with the no-peak warning it is expected to give off.
    state = warning('off', 'Alakazam:SpectralMeasure:noPeak');
    restore = onCleanup(@() warning(state));
    [varargout{1:nargout}] = run();
end

function hz = recordCall(calls, args)
%RECORDCALL  A stand-in peak finder: notes its arguments, answers 10.4 Hz.
    calls(calls.Count + 1) = args;
    hz = 10.4;
end

function row = bandRow(label, freq, channels)
    row = struct('label', label, 'freq', freq, 'channels', channels);
end

function [m, EEG] = runRows(EEG, rows, fundamentals, method)
    if nargin < 4; method = 'Hann'; end
    opts = struct('rows', {rows}, 'fundamentals', fundamentals, 'refChannel', '', ...
        'method', method, 'tapers', 3, 'snrNeighbours', 10, 'snrGuard', 1);
    printed = evalc('EEG = SpectralMeasure(EEG, opts);'); %#ok<NASGU>
    m = EEG.spectralMeasures;
end
