classdef AveragedStepsTest < matlab.unittest.TestCase
%AVERAGEDSTEPSTEST  Steps that wrap an EEGLAB function, run on an average.
%
%   An average holds one waveform per bin in the third dimension and says
%   trials = 1, which EEGLAB reads as a continuous recording. Interpolate
%   then returned the first bin alone, Select Data strung the bins together,
%   and Re-reference opened an EEGLAB question whose default answer stopped
%   the step. Every test here takes an average made by DefineBins and Average
%   from a simulated recording, and compares each bin with the same operation
%   worked out by hand or run on that bin's own trials.
%
%   See also TRANSTOOLS.OVERBINS.

    properties (TestParameter)
        nBins = struct('oneBin', 1, 'threeBins', 3)
    end

    properties
        Epoched
        Average
    end

    methods (TestClassSetup)
        function addSourceToPath(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fullfile(root, 'src'), 'IncludingSubfolders', true));
            testCase.assumeTrue(exist('pop_reref', 'file') == 2 && exist('eeg_emptyset', 'file') == 2, ...
                'EEGLAB is not on the path, so the steps that wrap it cannot be run.');
        end
    end

    methods (Test)
        function interpolateRebuildsTheChannelInEveryBin(testCase, nBins)
            [epoched, average] = simulatedAverage(nBins);
            opts = struct('channels', {{'Cz'}}, 'method', 'spherical');

            result = quietly(@() TransTools.invoke('Interpolate', average, opts));

            % Spherical splines are linear, so interpolating the trials and
            % averaging them gives the same waveform.
            trials = quietly(@() Interpolate(epoched, opts));
            expected = quietly(@() Average(trials, struct()));
            testCase.verifySameShape(result, average);
            testCase.verifyEqual(double(result.data), double(expected.data), 'AbsTol', 1e-4);
        end

        function interpolateForgetsTheErrorOfTheRebuiltChannelOnly(testCase)
            [~, average] = simulatedAverage(3);
            result = quietly(@() TransTools.invoke('Interpolate', average, ...
                struct('channels', {{'Cz'}}, 'method', 'spherical')));
            cz = strcmp({average.chanlocs.labels}, 'Cz');
            testCase.verifyTrue(all(isnan(result.stErr(cz, :))));
            testCase.verifyTrue(all(isnan(result.aSME(cz, :))));
            testCase.verifyEqual(result.stErr(~cz, :), average.stErr(~cz, :));
            testCase.verifyEqual(result.aSME(~cz, :), average.aSME(~cz, :));
        end

        function reRefSubtractsTheMeanInEveryBin(testCase, nBins)
            [~, average] = simulatedAverage(nBins);
            result = quietly(@() TransTools.invoke('ReRef', average, averageReference()));
            testCase.verifySameShape(result, average);
            testCase.verifyEqual(double(result.data), ...
                double(average.data - mean(average.data, 1)), 'AbsTol', 1e-4);
        end

        function reRefAddsTheOldReferenceInEveryBin(testCase, nBins)
            [~, average] = simulatedAverage(nBins);
            opts = averageReference();
            opts.implicitRef = 'POz';
            result = quietly(@() TransTools.invoke('ReRef', average, opts));
            w = sum(average.data, 1) / (size(average.data, 1) + 1);
            poz = strcmp({result.chanlocs.labels}, 'POz');
            testCase.verifyEqual(nnz(poz), 1);
            testCase.verifySize(result.data, size(average.data) + [1, zeros(1, ndims(average.data) - 1)]);
            testCase.verifyEqual(double(result.data(poz, :)), double(-w(1, :)), 'AbsTol', 1e-4);
        end

        function reRefCarriesTheNoiseCovarianceAlong(testCase)
        %REREFCARRIESTHENOISECOVARIANCEALONG  Re-referencing is one matrix, so
        %   the covariance of the result follows exactly: it is what Average
        %   finds when the trials were re-referenced first.
            [epoched, average] = simulatedAverage(3);
            result = quietly(@() TransTools.invoke('ReRef', average, averageReference()));
            trials = quietly(@() ReRef(epoched, averageReference()));
            expected = quietly(@() Average(trials, struct()));
            testCase.verifyEqual(double(result.noiseCov), double(expected.noiseCov), ...
                'AbsTol', 1e-4 * max(abs(expected.noiseCov(:))));
        end

        function reRefForgetsTheErrorOfEveryChannelItChanged(testCase)
            [~, average] = simulatedAverage(3);
            opts = averageReference();
            opts.exclude = {'T7'};
            result = quietly(@() TransTools.invoke('ReRef', average, opts));
            t7 = strcmp({average.chanlocs.labels}, 'T7');
            testCase.verifyTrue(all(isnan(result.stErr(~t7, :)), 'all'));
            testCase.verifyTrue(all(isnan(result.aSME(~t7, :)), 'all'));
            testCase.verifyEqual(result.stErr(t7, :), average.stErr(t7, :));
        end

        function selectDataRemovesChannelsFromEveryBin(testCase, nBins)
            [~, average] = simulatedAverage(nBins);
            opts = selection();
            opts.channels = struct('mode', 'Remove', 'labels', {{'T7', 'T8'}});
            result = quietly(@() TransTools.invoke('SelectData', average, opts));
            keep = ~ismember({average.chanlocs.labels}, {'T7', 'T8'});
            testCase.verifyEqual({result.chanlocs.labels}, {average.chanlocs(keep).labels});
            testCase.verifyEqual(double(result.data), double(average.data(keep, :, :)), 'AbsTol', 1e-4);
            testCase.verifyEqual(result.stErr, average.stErr(keep, :, :));
            testCase.verifyEqual(result.aSME, average.aSME(keep, :));
        end

        function selectDataKeepsTheSameWindowOfEveryBin(testCase, nBins)
        %   The yardstick is EEGLAB's rule for epochs: the same selection made
        %   on the trials, which leaves out the end point, and then averaged.
            [epoched, average] = simulatedAverage(nBins);
            opts = selection();
            opts.time = struct('mode', 'Keep', 'range', [0 400]);
            result = quietly(@() TransTools.invoke('SelectData', average, opts));
            expected = quietly(@() Average(SelectData(epoched, opts), struct()));
            testCase.verifyEqual(double(result.times), double(expected.times), 'AbsTol', 1e-6);
            testCase.verifyGreaterThanOrEqual(min(result.times), 0);
            testCase.verifyLessThanOrEqual(max(result.times), 400);
            testCase.verifyEqual(double(result.data), double(expected.data), 'AbsTol', 1e-4);
            testCase.verifyEqual(double(result.stErr), double(expected.stErr), 'AbsTol', 1e-4, ...
                'The standard error of the samples kept is still theirs.');
            testCase.verifyTrue(all(isnan(result.aSME), 'all'), ...
                'The aSME is of the mean over the whole epoch, which this no longer is.');
        end

        function selectDataTakesPointsAsItTakesTime(testCase, nBins)
            [epoched, average] = simulatedAverage(nBins);
            opts = selection();
            opts.points = struct('mode', 'Keep', 'range', [50 150]);
            result = quietly(@() TransTools.invoke('SelectData', average, opts));
            expected = quietly(@() Average(SelectData(epoched, opts), struct()));
            testCase.verifyEqual(double(result.data), double(expected.data), 'AbsTol', 1e-4);
            testCase.verifyEqual(double(result.times), double(expected.times), 'AbsTol', 1e-6);
        end

        function selectDataRefusesATrialSelectionOnAnAverage(testCase)
        %   An average has no trials to select, and its bins may be built from
        %   one another (a difference), so they are not taken for trials.
            [~, average] = simulatedAverage(3);
            opts = selection();
            opts.trials = struct('mode', 'Keep', 'indices', [1 2]);
            testCase.verifyError(@() quietly(@() SelectData(average, opts)), 'Alakazam:SelectData');
        end

        function measureStillFindsEveryBinAfterAStep(testCase)
            [~, average] = simulatedAverage(3);
            window = struct('label', 'W', 'start', 100, 'stop', 300, 'measure', 'Mean Amplitude', ...
                'polarity', 'Positive', 'width', [], 'localPoints', 0, 'fraction', [], ...
                'areaMode', 'signed', 'baseline', [], 'refChannel', '', 'channels', '');
            rebuilt = quietly(@() TransTools.invoke('Interpolate', average, ...
                struct('channels', {{'Cz'}}, 'method', 'spherical')));
            result = quietly(@() Measure(rebuilt, struct('windows', {{window}}, 'derivations', '')));
            testCase.verifySize(result.measurements{1}.amplitude, [size(average.data, 1), 3]);
        end
    end

    methods
        function verifySameShape(testCase, result, average)
            testCase.verifySize(result.data, size(average.data));
            testCase.verifyEqual(result.trials, 1);
            testCase.verifyEqual(char(string(result.DataFormat)), 'Averaged');
            testCase.verifyEqual(double(result.times), double(average.times), 'AbsTol', 1e-6);
            testCase.verifyEqual(numel(result.epoch), numel(average.epoch));
        end
    end
end

function opts = averageReference()
    opts = struct('mode', 'Average', 'refChannels', {{}}, 'exclude', {{}}, ...
        'keepref', true, 'implicitRef', '');
end

function opts = selection()
    opts = struct( ...
        'channels', struct('mode', '(off)', 'labels', {{}}), ...
        'time',     struct('mode', '(off)', 'range', [0 0]), ...
        'points',   struct('mode', '(off)', 'range', [1 200]), ...
        'trials',   struct('mode', '(off)', 'indices', []));
end

function varargout = quietly(step) %#ok<INUSD> used in the evalc text
%QUIETLY  Run STEP without EEGLAB's progress messages.
    varargout = cell(1, max(nargout, 1));
    [~, varargout{:}] = evalc('step()');
end

function [epoched, average] = simulatedAverage(nBins)
%SIMULATEDAVERAGE  A 16-channel simulated recording with positions, cut and
%   averaged by the application's own steps, so that the average carries
%   everything a real one does (events, epochs, errors, covariance).
    labels = {'Fp1', 'Fp2', 'F3', 'F4', 'C3', 'C4', 'P3', 'P4', 'O1', 'O2', ...
        'Fz', 'Cz', 'Pz', 'Oz', 'T7', 'T8'};
    stream = RandStream('twister', 'Seed', 4);
    nSamples = 12000;
    EEG = eeg_emptyset();
    EEG.srate = 250;
    EEG.data = cumsum(randn(stream, numel(labels), nSamples), 2) / 10;
    EEG.nbchan = numel(labels);
    EEG.pnts = nSamples;
    EEG.trials = 1;
    EEG.times = (0:nSamples - 1) / EEG.srate;
    EEG.xmin = 0;
    EEG.xmax = EEG.times(end);
    EEG.DataFormat = 'CONTINUOUS';
    EEG.DataType = 'TIMEDOMAIN';
    EEG.File = 'simulated.mat';
    EEG.id = 'simulated';
    EEG.chanlocs = struct('labels', labels);
    latency = 300:350:11000;
    EEG.event = struct('type', num2cell(1 + mod(0:numel(latency) - 1, nBins)), ...
        'latency', num2cell(latency));
    EEG = quietly(@() TransTools.FillChanlocs(EEG, 'Test', TransTools.Template1005File('Test')));

    lines = "epoch [-200,600] ms";
    for b = 1:nBins
        lines(end + 1) = sprintf('bin %d "b%d" %d', b, b, b); %#ok<AGROW>
    end
    epoched = quietly(@() DefineBins(EEG, struct('script', char(strjoin(lines, newline)))));
    average = quietly(@() Average(epoched, struct()));
end
