classdef SpectralMeasureInPhaseTest < matlab.unittest.TestCase
%SPECTRALMEASUREINPHASETEST  Spectral Measure's in-phase amplitude: each
%   trial's coefficient turned by the reference's phase in that trial and
%   projected onto the channel's own lag behind the reference, read from the
%   other trials, averaged over the bin's trials.
%
%   The recordings are cosines at 10 Hz, one second each, a whole number of
%   cycles: a channel at A uV with phase theta + lag beside a reference at
%   phase theta. The reference's phase changes from trial to trial, as a
%   flicker's does relative to the events, so the evoked amplitude cancels
%   while a response that follows the reference does not.
%
%   Run with: runtests('tests/SpectralMeasureInPhaseTest.m').
%
%   See also SPECTRALMEASURE, SPECTRALMEASURETEST.

    methods (TestClassSetup)
        function addSourceToPath(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            for p = {fullfile(root, 'src', 'Transformations', 'SpectralMeasure'), ...
                     fullfile(root, 'src', 'Transformations', 'Measure'), ...
                     fullfile(root, 'src', 'Transformations'), fullfile(root, 'src', 'Support'), ...
                     fullfile(root, 'src', 'Reports')}
                testCase.applyFixture(matlab.unittest.fixtures.PathFixture(p{1}));
            end
        end
    end

    methods (Test)
        function aResponseThatFollowsTheReferenceReadsItsAmplitude(testCase)
            theta = 2 * pi * (0:7) / 8;
            EEG = fixture(3, theta + 0.7, theta, ones(1, 8), {'Bin1'});
            m = measure(EEG, 'C1', '');

            testCase.verifyEqual(m.inPhaseAmplitude, 3, 'RelTol', 1e-3);
            testCase.verifyEqual(m.inPhaseLag, 0.7, 'AbsTol', 1e-3);
            testCase.verifyLessThan(m.amplitude, 1e-6, ...
                'The flicker''s phase changes from trial to trial, so the evoked amplitude cancels.');
        end

        function aResponseOffItsLagCountsByTheCosine(testCase)
            theta = 2 * pi * (0:7) / 8;
            lag = [zeros(1, 8), repmat(pi / 3, 1, 8)];
            EEG = fixture(3, [theta theta] + lag, [theta theta], [ones(1, 8), 2 * ones(1, 8)], {'Bin1', 'Bin2'});

            m = measure(EEG, 'C1', 'Bin1');
            testCase.verifyEqual(m.inPhaseAmplitude, [3, 3 * cos(pi / 3)], 'RelTol', 1e-3);

            % From every trial, the lag lies between the two, pi/6 from each;
            % the other 15 show a trial 7 of its own lag and 8 of the other.
            m = measure(EEG, 'C1', '');
            testCase.verifyEqual(m.inPhaseLag, pi / 6, 'AbsTol', 1e-3);
            drift = angle(7 + 8 * exp(1i * pi / 3));
            testCase.verifyEqual(m.inPhaseAmplitude, 3 * cos(drift) * [1 1], 'RelTol', 1e-3);
        end

        function noiseAveragesToZeroWhereCoherenceDoesNot(testCase)
        %NOISEAVERAGESTOZEROWHERECOHERENCEDOESNOT  Sixty bins of three trials of
        %   noise beside the flicker: their coherence sits near 1/3, by chance
        %   alone, while their in-phase amplitude averages to zero. The lag
        %   is read from a bin with a response.
            rng(7);
            nNoise = 60;
            theta = 2 * pi * rand(1, 40 + 3 * nNoise);
            amp = [3 * ones(1, 40), zeros(1, 3 * nNoise)];
            binOf = [ones(1, 40), 1 + kron(1:nNoise, [1 1 1])];
            labels = [{'Signal'}, arrayfun(@(k) sprintf('Noise%d', k), 1:nNoise, 'UniformOutput', false)];
            EEG = fixture(amp, theta + 0.4, theta, binOf, labels);
            EEG.data(1, :, :) = EEG.data(1, :, :) + randn(1, size(EEG.data, 2), size(EEG.data, 3));

            m = measure(EEG, 'C1', 'Signal');
            testCase.verifyEqual(m.inPhaseAmplitude(1), 3, 'RelTol', 0.05);
            noise = m.inPhaseAmplitude(2:end);
            testCase.verifyLessThan(abs(mean(noise)), 0.05, ...
                'Noise beside the flicker should average to zero, not to a value that grows as the trials fall.');
            testCase.verifyGreaterThan(mean(m.coherence(2:end)), 0.2, ...
                'The comparison this rests on: three trials of noise read a coherence near 1/3.');
        end

        function noiseReadsZeroWhereverTheLagIsRead(testCase)
        %NOISEREADSZEROWHEREVERTHELAGISREAD  400 channels of noise beside the
        %   flicker, 20 trials in each of two bins. Projected onto one lag read
        %   from all the trials, itself included, a channel reads 1.25 standard
        %   errors high, 22 standard errors over the 400 of them.
            rng(11);
            nChannels = 400;
            EEG = noiseFixture(nChannels, 2 * pi * rand(1, 40), [ones(1, 20), 2 * ones(1, 20)], {'A', 'B'});
            for lagBins = {'', 'A'}
                m = measure(EEG, '', lagBins{1});
                values = m.inPhaseAmplitude(1:nChannels, :);
                error = std(values) / sqrt(nChannels);
                testCase.verifyLessThan(abs(mean(values)), 4 * error, ...
                    sprintf('Noise reads as a response with the lag from "%s".', lagBins{1}));
                difference = values(:, 1) - values(:, 2);
                testCase.verifyLessThan(abs(mean(difference)), 4 * std(difference) / sqrt(nChannels), ...
                    sprintf('The bins differ with the lag from "%s", in noise.', lagBins{1}));
            end
        end

        function overlappingEpochsDoNotLendEachOtherTheirNoise(testCase)
        %OVERLAPPINGEPOCHSDONOTLENDEACHOTHERTHEIRNOISE  Epochs of one second
        %   cut every quarter of a second from one recording of noise: three
        %   quarters of each is also in its neighbour.
            rng(12);
            nChannels = 400; nT = 24; srate = 250; step = 60;
            t = (0:srate + nT * step - 1) / srate;
            recording = [randn(nChannels, numel(t)); cos(2 * pi * 10 * t + 1)];
            starts = 1 + (0:nT - 1) * step;
            EEG = noiseFixture(nChannels, zeros(1, nT), ones(1, nT), {'A'});
            for k = 1:nT
                EEG.data(:, :, k) = recording(:, starts(k):starts(k) + srate - 1);
            end
            readAsSeparate = measure(EEG, '', '').inPhaseAmplitude(1:nChannels);
            EEG.etc.alz.epochStart = starts;
            values = measure(EEG, '', '').inPhaseAmplitude(1:nChannels);

            standardError = @(v) std(v) / sqrt(nChannels);
            testCase.verifyLessThan(abs(mean(values)), 4 * standardError(values));
            testCase.verifyGreaterThan(mean(readAsSeparate), 4 * standardError(readAsSeparate), ...
                'What this rests on: taken as separate trials, overlapping epochs share their noise.');
        end

        function aTrialNeedsAnotherToReadItsLagFrom(testCase)
            theta = 2 * pi * (0:3) / 4;
            EEG = fixture(3, theta, theta, [1 2 2 2], {'One', 'Three'});
            [printed, m] = evalc('measure(EEG, ''C1'', ''One'')');
            testCase.verifyEqual(m.inPhaseAmplitude, [NaN 3], 'RelTol', 1e-3);
            testCase.verifySubstring(printed, 'is to be read from one trial');
        end

        function aPoolIsTheMeanOfItsMembersEachByItsOwnLag(testCase)
        %APOOLISTHEMEANOFITSMEMBERSEACHBYITSOWNLAG  Two electrodes in
        %   antiphase: their mean waveform is flat, but each follows the
        %   flicker in full.
            theta = 2 * pi * (0:7) / 8;
            EEG = fixture(3, [theta; theta + pi], theta, ones(1, 8), {'Bin1'}, {'C1', 'C2'});
            m = measure(EEG, '{C1 C2}', '');

            testCase.verifyEqual(m.inPhaseAmplitude, 3, 'RelTol', 1e-3);
            testCase.verifyLessThan(m.amplitude, 1e-6);
        end

        function aRejectedTrialIsLeftOut(testCase)
            theta = 2 * pi * (0:7) / 8;
            EEG = fixture(3, theta + 0.7, theta, ones(1, 8), {'Bin1'});
            want = measure(EEG, 'C1', '');
            EEG.data(:, :, end + 1) = NaN;
            EEG.bindesc.trials = 1:9;
            got = measure(EEG, 'C1', '');

            testCase.verifyEqual(got.inPhaseAmplitude, want.inPhaseAmplitude, 'AbsTol', 1e-12);
        end

        function whereTheLagCameFromIsKept(testCase)
            theta = 2 * pi * (0:3) / 4;
            EEG = fixture(3, [theta theta], [theta theta], [1 1 1 1 2 2 2 2], {'Task images', 'Rest'});
            result = SpectralMeasure(EEG, options('C1', 'PD', 'Task images'));

            testCase.verifyEqual(result.etc.alz.spectralMeasure.inPhaseLagBins, {'Task images'});
            testCase.verifyEqual(result.etc.alz.spectralMeasure.inPhaseLagTrials, 4);
        end

        function aBinThatIsNotThereIsRefused(testCase)
            theta = 2 * pi * (0:3) / 4;
            EEG = fixture(3, theta, theta, ones(1, 4), {'Bin1'});
            testCase.verifyError(@() SpectralMeasure(EEG, options('C1', 'PD', 'Nope')), ...
                'Alakazam:SpectralMeasure');
        end

        function withTheBoxcarItIsTheDefinitionWrittenOut(testCase)
        %WITHTHEBOXCARITISTHEDEFINITIONWRITTENOUT  No taper, 2/n scaling, each
        %   trial turned by the reference's phase (gcpt_5_extract_DVs's
        %   fourier60) and projected onto the lag of the other 39. That script
        %   projects onto the lag of all 40, which reads a little higher. The
        %   response is there only in the last quarter of each epoch, in
        %   noise, so a taper that weighs the middle reads it otherwise.
            rng(3);
            srate = 250; n = 250; nT = 40;
            t = (0:n - 1) / srate;
            theta = 2 * pi * rand(1, nT);
            data = zeros(2, n, nT);
            for k = 1:nT
                data(1, :, k) = 4 * (t >= 0.75) .* cos(2 * pi * 10 * t + theta(k) + 0.9) + randn(1, n);
                data(2, :, k) = cos(2 * pi * 10 * t + theta(k));
            end
            bins = struct('index', {1, 2}, 'label', {'Bin1', 'Bin2'}, 'trials', {1:20, 21:40});
            EEG = struct('DataFormat', 'EPOCHED', 'srate', srate, ...
                'chanlocs', struct('labels', {'C1', 'PD'}), 'data', data, 'bindesc', bins);

            w = exp(-2i * pi * 10 * t(:)) * 2 / n;
            X = squeeze(data(1, :, :)).' * w;
            P = squeeze(data(2, :, :)).' * w;
            z = X .* conj(P) ./ abs(P);
            phi = angle(mean(z));
            turned = zeros(1, nT);
            for k = 1:nT
                turned(k) = real(z(k) * exp(-1i * angle(mean(z([1:k - 1, k + 1:nT])))));
            end
            expected = [mean(turned(1:20)), mean(turned(21:40))];
            script = mean(real(z * exp(-1i * phi)));

            opts = options('C1', 'PD', '');
            opts.method = 'Boxcar';
            result = SpectralMeasure(EEG, opts);
            m = result.spectralMeasures{1};
            testCase.verifyEqual(m.inPhaseAmplitude, expected, 'RelTol', 1e-9);
            testCase.verifyEqual(m.inPhaseLag, phi, 'AbsTol', 1e-9);
            testCase.verifyEqual(mean(m.inPhaseAmplitude), script, 'RelTol', 0.01, ...
                'On a clear response the two are nearly the same.');
            testCase.verifyLessThan(mean(m.inPhaseAmplitude), script);

            opts.method = 'Hann';
            result = SpectralMeasure(EEG, opts);
            hann = result.spectralMeasures{1}.inPhaseAmplitude;
            testCase.verifyLessThan(hann, 0.6 * expected, ...
                'Hann hardly counts the end of the epoch, where the response is.');
        end

        function aBoxcarOffTheGridIsWarnedAbout(testCase)
            theta = 2 * pi * (0:7) / 8;
            EEG = fixture(3, theta + 0.7, theta, ones(1, 8), {'Bin1'});
            opts = options('C1', 'PD', '');
            opts.method = 'Boxcar';
            testCase.verifyWarningFree(@() SpectralMeasure(EEG, opts), ...
                'Ten cycles of 10 Hz in a second: on the grid.');
            opts.rows{1}.freq = '10.5';
            testCase.verifyWarning(@() SpectralMeasure(EEG, opts), 'Alakazam:SpectralMeasure:boxcarOffGrid');
            opts.method = 'Hann';
            testCase.verifyWarningFree(@() SpectralMeasure(EEG, opts), 'Only the boxcar leaks that much.');
        end

        function theReportNamesTheTaper(testCase)
            theta = 2 * pi * (0:7) / 8;
            EEG = fixture(3, theta + 0.7, theta, ones(1, 8), {'Bin1'});
            opts = options('C1', 'PD', '');
            hann = SpectralMeasure(EEG, opts);
            hann.params = opts;   % as the app keeps a node's settings
            opts.method = 'Boxcar';
            box = SpectralMeasure(EEG, opts);
            box.params = opts;
            entry = @(result) struct('subject', 'S1', 'datasetType', 'subject', 'group', '', ...
                'person', 'S1', 'session', '', 'EEG', result);
            testCase.verifySubstring(ReportSections.inPhaseMethodText(entry(box)), 'without a taper (boxcar)');
            testCase.verifySubstring(ReportSections.inPhaseMethodText(entry(hann)), 'with a Hann taper');
            testCase.verifySubstring(ReportSections.inPhaseMethodText([entry(hann), entry(box)]), ...
                'did not use the same taper');
        end

        function theReportSaysWhenALagWasSharedWithTheTrial(testCase)
        %THEREPORTSAYSWHENALAGWASSHAREDWITHTHETRIAL  A node made before the lag
        %   was read from the other trials holds other values, and has no
        %   record of it.
            theta = 2 * pi * (0:7) / 8;
            EEG = fixture(3, theta + 0.7, theta, ones(1, 8), {'Bin1'});
            result = SpectralMeasure(EEG, options('C1', 'PD', ''));
            entry = struct('subject', 'S1', 'datasetType', 'subject', 'group', '', ...
                'person', 'S1', 'session', '', 'EEG', result);
            older = entry;
            older.subject = 'S2';
            older.EEG.etc.alz.spectralMeasure = rmfield(result.etc.alz.spectralMeasure, 'inPhaseLagFrom');
            testCase.verifySubstring(ReportSections.inPhaseMethodText(entry), 'read from the other trials only');
            testCase.verifyEmpty(strfind(ReportSections.inPhaseMethodText(entry), 'does not hold'));
            testCase.verifySubstring(ReportSections.inPhaseMethodText([entry, older]), 'does not hold for S2');
        end

        function withoutAReferenceThereIsNone(testCase)
            theta = 2 * pi * (0:3) / 4;
            EEG = fixture(3, theta, theta, ones(1, 4), {'Bin1'});
            result = SpectralMeasure(EEG, options('C1', '', ''));

            testCase.verifyTrue(all(isnan(result.spectralMeasures{1}.inPhaseAmplitude(:))));
        end

        function theCsvCarriesItOnlyWithAReference(testCase)
            theta = 2 * pi * (0:3) / 4;
            EEG = fixture(3, theta, theta, ones(1, 4), {'Bin1'});
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;

            for ref = {'PD', ''}
                result = SpectralMeasure(EEG, options('C1', ref{1}, ''));
                file = fullfile(folder, sprintf('spectral-%d.csv', isempty(ref{1})));
                exportSpectralCSV(struct('subject', 'S1', 'datasetType', 'subject', 'group', '', ...
                    'person', 'S1', 'session', '', 'EEG', result), file);
                types = readtable(file, 'TextType', 'char').measure_type;
                testCase.verifyEqual(any(strcmp(types, 'in_phase_amplitude')), ~isempty(ref{1}), ...
                    sprintf('Reference "%s".', ref{1}));
            end
        end
    end
end

% ======================================================================= %
function EEG = fixture(amp, phases, refPhases, binOf, binLabels, channels)
%FIXTURE  Epochs of one second at 250 Hz: each channel a 10 Hz cosine of
%   amplitude AMP (one value, or one per trial) and phase PHASES (channels x
%   trials), beside a reference, PD, at phase REFPHASES. Trial k falls in bin
%   BINOF(k), labelled from BINLABELS.
    if nargin < 6
        channels = {'C1'};
    end
    srate = 250;
    t = (0:srate - 1) / srate;
    nT = numel(refPhases);
    if isscalar(amp)
        amp = repmat(amp, 1, nT);
    end
    data = zeros(numel(channels) + 1, srate, nT);
    for k = 1:nT
        for c = 1:numel(channels)
            data(c, :, k) = amp(k) * cos(2 * pi * 10 * t + phases(c, k));
        end
        data(end, :, k) = cos(2 * pi * 10 * t + refPhases(k));
    end
    bindesc = struct('index', {}, 'label', {}, 'trials', {});
    for b = 1:numel(binLabels)
        bindesc(b) = struct('index', b, 'label', binLabels{b}, 'trials', find(binOf == b));
    end
    EEG = struct('DataFormat', 'EPOCHED', 'srate', srate, ...
        'chanlocs', struct('labels', [channels, {'PD'}]), 'data', data, 'bindesc', bindesc);
end

function EEG = noiseFixture(nChannels, refPhases, binOf, binLabels)
%NOISEFIXTURE  NCHANNELS channels of white noise (SD 1 uV) beside a reference
%   at phase REFPHASES.
    nT = numel(refPhases);
    EEG = fixture(0, zeros(nChannels, nT), refPhases, binOf, binLabels, ...
        arrayfun(@(c) sprintf('N%d', c), 1:nChannels, 'UniformOutput', false));
    EEG.data(1:nChannels, :, :) = randn(nChannels, size(EEG.data, 2), nT);
end

function opts = options(channels, ref, lagBins)
    opts = struct('rows', {{struct('label', 'R', 'freq', '10', 'channels', channels)}}, ...
        'fundamentals', '', 'refChannel', ref, 'method', 'Hann', 'tapers', 3, ...
        'snrNeighbours', 10, 'snrGuard', 1, 'inPhaseLagBins', lagBins);
end

function m = measure(EEG, channels, lagBins)
%MEASURE  The one row's result, measured against PD.
    result = SpectralMeasure(EEG, options(channels, 'PD', lagBins));
    m = result.spectralMeasures{1};
end
