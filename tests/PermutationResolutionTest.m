classdef PermutationResolutionTest < matlab.unittest.TestCase
%PERMUTATIONRESOLUTIONTEST  What the number of subjects allows a cluster test
%   to say. A design has a limited number of distinct relabellings, the
%   observed one is one of them, and no p can be smaller than its share.
%
%   See also CLUSTERSTATS.PERMUTATIONRESOLUTION, CLUSTERSTATS.INCLUDEOBSERVED,
%   CLUSTERSTATS.

    methods (TestClassSetup)
        function addSourceToPath(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            for p = {fullfile(root, 'src'), fullfile(root, 'src', 'Transformations'), ...
                     fullfile(root, 'src', 'Support'), fullfile(root, 'src', 'Reports'), fullfile(root, 'tests')}
                testCase.applyFixture(matlab.unittest.fixtures.PathFixture(p{1}));
            end
        end
    end

    methods (Test)
        function aWithinSubjectDesignHasTwoToTheNRelabellings(testCase)
            r = ClusterStats.permutationResolution('all', struct('mode', 'vsZero'), 5, 0);
            testCase.verifyEqual(r.nDistinct, 32);
            testCase.verifyEqual(r.nRun, 32);
            testCase.verifyEqual(r.smallestP, 2 / 32, 'Two tails, so twice the share of one relabelling.');
            r = ClusterStats.permutationResolution('all', struct('mode', 'paired'), 6, 1);
            testCase.verifyEqual(r.smallestP, 1 / 64, 'One tail.');
        end

        function aSampledTestIsLimitedByItsDraws(testCase)
            r = ClusterStats.permutationResolution(1000, struct('mode', 'paired'), 20, 0);
            testCase.verifyEqual(r.nRun, 1000);
            testCase.verifyEqual(r.smallestP, 2 / 1001);
            testCase.verifyEqual(r.observedShare, 0);
        end

        function twoSmallGroupsHaveFewDistinctSplits(testCase)
        %   Three against three: 20 ways to split six people. Drawing 1000 of
        %   them repeats each about 50 times, the observed one included.
            contrast = struct('mode', 'independent', 'groupOf', {{'a', 'a', 'a', 'b', 'b', 'b'}});
            r = ClusterStats.permutationResolution(1000, contrast, 6, 0);
            testCase.verifyEqual(r.nDistinct, 20);
            testCase.verifyGreaterThanOrEqual(r.smallestP, 2 / 20);
            testCase.verifyLessThan(r.smallestP, 2 / 20 + 2 / 1000);
        end

        function theTextSaysWhatLimitsIt(testCase)
            few = ClusterStats.permutationResolution('all', struct('mode', 'vsZero'), 5, 0);
            testCase.verifySubstring(few.text, '.0625');
            testCase.verifySubstring(few.text, '32');
            testCase.verifySubstring(ClusterStats.cannotReach(few, 0.05), 'cannot be significant');
            many = ClusterStats.permutationResolution(1000, struct('mode', 'vsZero'), 20, 0);
            testCase.verifySubstring(many.text, '.001998');
            testCase.verifyEmpty(ClusterStats.cannotReach(many, 0.05));
        end

        function theObservedLabellingCountsInEveryRoute(testCase)
        %THEOBSERVEDLABELLINGCOUNTSINEVERYROUTE  Five subjects with an effect
        %   nobody could miss. No other relabelling reaches it, so its p is
        %   the observed one's own share, 1 in 32 per tail: .0625, not 0.
            FieldTripFixtures.require(testCase);
            testCase.assumeTrue(~isempty(which('readlocs')), 'EEGLAB is not on the path.');
            files = testCase.writeFiles(effectSubjects(5));
            for correction = {'cluster', 'tfce'}
                summary = FieldTripFixtures.quietly(@() ClusterStats(files, ...
                    struct('mode', 'vsZero', 'bin', 'A'), struct('correctm', correction{1})));
                testCase.verifyEqual(min(summary.stat.prob, [], 'all'), 2 / 32, 'AbsTol', 1e-12, correction{1});
                testCase.verifyFalse(any(summary.stat.mask, 'all'), correction{1});
                testCase.verifyFalse(any([summary.clusters.significant]), correction{1});
                testCase.verifyEqual(summary.resolution.smallestP, 2 / 32);
            end
        end

        function sixSubjectsCanJustReachSignificance(testCase)
            FieldTripFixtures.require(testCase);
            testCase.assumeTrue(~isempty(which('readlocs')), 'EEGLAB is not on the path.');
            summary = FieldTripFixtures.quietly(@() ClusterStats(testCase.writeFiles(effectSubjects(6)), ...
                struct('mode', 'vsZero', 'bin', 'A'), struct('correctm', 'cluster')));
            testCase.verifyEqual(summary.clusters(1).pValue, 2 / 64, 'AbsTol', 1e-12);
            testCase.verifyTrue(summary.clusters(1).significant);
        end

        function anExhaustiveTestIsNotSplitOverWorkers(testCase)
        %   'all' is a word, not a number of draws to divide: a within-subject
        %   test of ten people or fewer stopped with an error when more than
        %   one worker was asked for.
            FieldTripFixtures.require(testCase);
            subjects = cellfun(@(EEG) ClusterStats.toFieldTripTimelock(EEG, 'A'), effectSubjects(5), 'UniformOutput', false);
            zeroed = cellfun(@ClusterStats.zeroTimelock, subjects, 'UniformOutput', false);
            [design, ivar, uvar] = ClusterStats.pairedDesign(5);
            cfg = struct('method', 'montecarlo', 'statistic', 'ft_statfun_depsamplesT', 'correctm', 'max', ...
                'tail', 0, 'alpha', 0.05, 'numrandomization', 'all', 'design', design, 'ivar', ivar, ...
                'uvar', uvar, 'randomseedBase', 1);
            run = @(workers) FieldTripFixtures.quietly(@() ...
                ClusterStats.runMontecarlo(cfg, [subjects, zeroed], workers));
            testCase.verifyEqual(run(4).prob, run(1).prob);
        end
    end

    methods
        function files = writeFiles(testCase, subjects)
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            files = cell(1, numel(subjects));
            for i = 1:numel(subjects)
                EEG = subjects{i};
                files{i} = fullfile(folder, sprintf('s%d.mat', i));
                save(files{i}, 'EEG');
            end
        end
    end
end

function subjects = effectSubjects(n)
%EFFECTSUBJECTS  N Averaged subjects with the same 10 uV deflection from 100
%   to 200 ms on every channel, in noise of 0.1 uV.
    rng(4, 'twister');
    labels = {'Fz', 'F3', 'F4', 'Cz', 'C3', 'C4', 'Pz', 'P3', 'P4', 'Oz'};
    times = -100:10:300;
    subjects = cell(1, n);
    for i = 1:n
        x = 0.1 * randn(numel(labels), numel(times));
        x(:, times >= 100 & times <= 200) = x(:, times >= 100 & times <= 200) + 10;
        subjects{i} = struct('data', x, 'chanlocs', struct('labels', labels), 'times', times, ...
            'srate', 100, 'nbchan', numel(labels), 'trials', 1, 'pnts', numel(times), ...
            'DataFormat', "Averaged", 'id', sprintf('s%d', i), 'setname', sprintf('s%d', i), ...
            'bindesc', struct('index', 1, 'label', 'A', 'combo', [], 'n', 40));
    end
end
