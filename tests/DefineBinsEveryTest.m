classdef DefineBinsEveryTest < matlab.unittest.TestCase
%DEFINEBINSEVERYTEST  DefineBins' 'every': a stretch after a matched event
%   cut into consecutive epochs (DefineBinsEngine.segmentEvents).
%
%   The fixture is continuous data at 100 Hz whose value at every sample is
%   that sample's own index, so an epoch's first value says exactly where in
%   the recording it was cut from.
%
%   Run with: runtests('tests/DefineBinsEveryTest.m').

    methods (TestClassSetup)
        function addSourceToPath(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fullfile(root, 'src'), 'IncludingSubfolders', true));
        end
    end

    methods (Test)
        function aStretchIsCutIntoConsecutiveEpochs(testCase)
            % rest at sample 1001; [1000, 9000] ms is samples 1101 to 1901, and
            % 2-s epochs every 1 s fit from 1101 to 1701 (the last ends at 1900).
            out = runBins(sprintf('bin 1 "Rest" 150 every 1000 ms within [1000, 9000] ms\nepoch [0, 2000] ms'));
            testCase.verifyEqual(numel(TransTools.BinTrials(out, 1)), 7);
            testCase.verifyEqual(out.bindesc(1).n, 7);
            testCase.verifyEqual(squeeze(out.data(1, 1, :))', 1101:100:1701, ...
                'Each epoch starts where the step puts it.');
            testCase.verifyEqual(size(out.data, 2), 200);
        end

        function theStretchIsIndependentOfTheEpochWindow(testCase)
            % The same stretch, with the epoch window before time zero: the
            % pieces still tile the stretch, not the window around the event.
            out = runBins(sprintf('bin 1 "Rest" 150 every 2000 ms within [1000, 9000] ms\nepoch [-5000, -3000] ms'));
            testCase.verifyEqual(squeeze(out.data(1, 1, :))', 1101:200:1701);
        end

        function piecesMayOverlapAndCarryWhereTheyCameFrom(testCase)
            % a 3-s stretch holds 2-s pieces starting at 1.0, 1.5 and 2.0 s
            out = runBins(sprintf('bin 1 "Rest" 150 every 500 ms within [1000, 4000] ms\nepoch [0, 2000] ms'));
            testCase.verifyEqual(squeeze(out.data(1, 1, :))', [1101 1151 1201]);
            pieces = out.event(~cellfun(@isempty, {out.event.segment}));
            testCase.verifyEqual([pieces.segment], 1:3);
            testCase.verifyEqual([pieces.segmentOf], [1001 1001 1001], 'The latency of the rest marker.');
        end

        function otherBinsAreUntouched(testCase)
            script = sprintf(['bin 1 "Rest" 150 every 2000 ms within [0, 8000] ms\n' ...
                'bin 2 "Stimulus" 11\nepoch [0, 2000] ms']);
            out = runBins(script);
            testCase.verifyEqual(numel(TransTools.BinTrials(out, 1)), 4);
            testCase.verifyEqual(numel(TransTools.BinTrials(out, 2)), 2);
            first = squeeze(out.data(1, 1, :))';
            testCase.verifyEqual(first(TransTools.BinTrials(out, 2)), [3001 4001], ...
                'The stimuli are cut at their own events.');
        end

        function theMatchedEventIsATrialOnlyForAnotherBin(testCase)
            % 150 is in both bins: bin 2 keeps it as one trial at the event
            % itself, bin 1 gets the pieces.
            script = sprintf(['bin 1 "Rest" 150 every 2000 ms within [1000, 5000] ms\n' ...
                'bin 2 "Rest onset" 150\nepoch [0, 2000] ms']);
            out = runBins(script);
            first = squeeze(out.data(1, 1, :))';
            testCase.verifyEqual(first(TransTools.BinTrials(out, 2)), 1001);
            testCase.verifyEqual(first(TransTools.BinTrials(out, 1)), [1101 1301]);
        end

        function eachStretchFollowsItsOwnEvent(testCase)
            EEG = indexedEEG();
            EEG.event(end + 1) = struct('type', 'S150', 'latency', 6001);
            out = DefineBins(EEG, struct('script', sprintf( ...
                'bin 1 "Rest" 150 every 3000 ms within [0, 6000] ms\nepoch [0, 3000] ms')));
            testCase.verifyEqual(squeeze(out.data(1, 1, :))', [1001 1301 6001 6301]);
        end

        function whatCannotBeCutIsRefused(testCase)
            EEG = indexedEEG();
            for script = {sprintf('bin 1 "R" 150 every 1000 ms\nepoch [0, 1000] ms'), ...      % no stretch
                    sprintf('bin 1 "R" 150 every 0 ms within [0, 5000] ms\nepoch [0, 1000] ms'), ...
                    sprintf('bin 1 "R" 150 every 1000 ms within [0, 5] events\nepoch [0, 1000] ms'), ...
                    'bin 1 "R" 150 every 1000 ms within [0, 5000] ms'}                       % no epoch
                testCase.verifyError(@() DefineBins(EEG, struct('script', script{1})), ?MException, script{1});
            end
        end
    end
end

% ======================================================================= %
function out = runBins(script)
    out = DefineBins(indexedEEG(), struct('script', script));
end

function EEG = indexedEEG()
%INDEXEDEEG  100 s of two channels at 100 Hz, each sample holding its own
%   index; a rest marker at sample 1001 and two stimuli at 3001 and 4001.
    n = 10000;
    EEG = struct('srate', 100, 'nbchan', 2, 'pnts', n, 'trials', 1, ...
        'data', [1:n; -(1:n)], 'times', (0:n - 1) * 10, 'DataFormat', 'CONTINUOUS', ...
        'chanlocs', struct('labels', {'A', 'B'}), ...
        'event', struct('type', {'S150', 'S 11', 'S 11'}, 'latency', {1001, 3001, 4001}));
end
