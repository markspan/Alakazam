classdef AutoEyeICACacheTest < matlab.unittest.TestCase
%AUTOEYEICACACHETEST  AutoEyeICA reuses a decomposition it has already made for
%   the same data, so changing the eye threshold prunes rather than decomposes.
%
%   ICA is the one step of the RIFT chain that varies by an order of magnitude
%   between recordings (13 s typically, 111 s on one of ten). The
%   decomposition and ICLabel's classification do not
%   depend on the eye threshold, so they are kept (TransTools.IcaCache, and on
%   the node under etc.alz.eyeICA.decomposition) and only the pruning is redone.
%
%   Needs EEGLAB with FastICA and ICLabel, as DimigenRiftTemplateTest does, and is
%   skipped where they are missing. One case takes FastICA off the path for a
%   while: without it AutoEyeICA falls back to extended Infomax, and used to do
%   so through pop_runica's own dialog, which nobody could answer in a batch run.
%
%   Run with: runtests('tests/AutoEyeICACacheTest.m').
%
%   See also AUTOEYEICA, TRANSTOOLS.ICACACHE, DATAKEY.

    methods (TestClassSetup)
        function addSourceToPathAndCheckTools(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root, 'src')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fullfile(root, 'src', 'Transformations'), 'IncludeSubfolders', true));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root, 'src', 'Support')));
            try
                EEGLabEnvironment.ensure();
            catch
                % The assumptions below say exactly what is missing.
            end
            testCase.assumeTrue(~isempty(which('pop_select')), 'EEGLAB is not available.');
            testCase.assumeTrue(~isempty(which('fastica')), ...
                'FastICA is not available; AutoEyeICA would open pop_runica''s own dialog.');
            testCase.assumeTrue(~isempty(which('iclabel')), 'ICLabel is not available.');
        end
    end

    methods (TestMethodSetup)
        function emptyTheCache(~)
            TransTools.IcaCache('clear');
        end
    end

    methods (Test)
        function aSecondRunOnTheSameDataReusesTheDecompositionAndOnlyRePrunes(testCase)
            EEG = testCase.recording();

            first = AutoEyeICA(EEG, struct('EyeThreshold', 0.99));
            testCase.verifyEqual(TransTools.IcaCache('hits'), 0, 'The first run has nothing to reuse.');
            second = AutoEyeICA(EEG, struct('EyeThreshold', 0.2));

            testCase.verifyEqual(TransTools.IcaCache('hits'), 1, ...
                'Changing only the threshold must be answered from the cache.');
            a = first.etc.alz.eyeICA.decomposition;
            b = second.etc.alz.eyeICA.decomposition;
            testCase.verifyEqual(b.icaweights, a.icaweights, ...
                'The decomposition is the one stored.');

            % Each result prunes exactly what its own threshold asks of the SAME
            % classification.
            classes = a.etc.ic_classification.ICLabel.classes;
            probs = a.etc.ic_classification.ICLabel.classifications;
            eyeCol = find(strcmpi(classes, 'Eye'), 1);
            testCase.verifyEqual(first.etc.alz.eyeICA.removed, find(probs(:, eyeCol) > 0.99)');
            testCase.verifyEqual(second.etc.alz.eyeICA.removed, find(probs(:, eyeCol) > 0.2)');
            testCase.verifyEqual(second.etc.alz.eyeICA.nComponents, size(probs, 1));
        end

        function pruningFromTheCacheRemovesExactlyTheComponentsAskedFor(testCase)
        %PRUNINGFROMTHECACHEREMOVESEXACTLYTHECOMPONENTSASKEDFOR  On this synthetic data
        %   ICLabel finds no eye components at any sensible threshold, so the test above
        %   prunes nothing. Here the threshold is the median of the eye probabilities, so
        %   about half the components go, and the pruned data is compared with the data
        %   minus those components' own projection, computed independently from the
        %   stored weights.
            EEG = testCase.recording();
            first = AutoEyeICA(EEG, struct('EyeThreshold', 0.99));    % prunes nothing
            d = first.etc.alz.eyeICA.decomposition;
            probs = d.etc.ic_classification.ICLabel.classifications;
            eyeCol = find(strcmpi(d.etc.ic_classification.ICLabel.classes, 'Eye'), 1);
            threshold = median(probs(:, eyeCol));

            pruned = AutoEyeICA(EEG, struct('EyeThreshold', threshold));

            testCase.verifyEqual(TransTools.IcaCache('hits'), 1, 'The pruning should come from the cache.');
            removed = pruned.etc.alz.eyeICA.removed;
            testCase.assertNotEmpty(removed);
            testCase.assertLessThan(numel(removed), size(probs, 1));
            testCase.verifyEqual(removed, find(probs(:, eyeCol) > threshold)');
            testCase.verifyEqual(size(pruned.icaweights, 1), size(probs, 1) - numel(removed), ...
                'The weights that remain describe the components that survive.');

            before = double(first.data(d.icachansind, :));
            activations = (d.icaweights * d.icasphere) * before;
            expected = before - d.icawinv(:, removed) * activations(removed, :);
            testCase.verifyEqual(double(pruned.data(d.icachansind, :)), expected, ...
                'AbsTol', 1e-3 * max(abs(expected(:))));
        end

        function aDecompositionPrimedFromAStoredNodeIsUsedInALaterSession(testCase)
        %ADECOMPOSITIONPRIMEDFROMASTOREDNODEISUSEDINALATERSESSION  Recalculate hands
        %   the decomposition kept on the node to the session cache; it is found
        %   again by the hash of the data, so it serves this data and no other.
            EEG = testCase.recording();
            first = AutoEyeICA(EEG, struct('EyeThreshold', 0.99));
            stored = first.etc.alz.eyeICA.decomposition;

            TransTools.IcaCache('clear');                % a new session
            TransTools.IcaCache('put', stored.key, stored);
            again = AutoEyeICA(EEG, struct('EyeThreshold', 0.5));

            testCase.verifyEqual(TransTools.IcaCache('hits'), 1);
            testCase.verifyEqual(again.etc.alz.eyeICA.decomposition.icaweights, stored.icaweights);

            other = EEG;
            other.data = other.data * 1.01;              % different data, same channels
            AutoEyeICA(other, struct('EyeThreshold', 0.5));
            testCase.verifyEqual(TransTools.IcaCache('hits'), 1, ...
                'A decomposition must not be reused for data it was not computed from.');
        end

        function theComponentsAreClassifiedByICLabelsDefaultNetwork(testCase)
        %THECOMPONENTSARECLASSIFIEDBYICLABELSDEFAULTNETWORK  ICLabel's own
        %   recommendation: its 'beta' network is only for replicating old
        %   results.
            EEG = testCase.recording();

            result = AutoEyeICA(EEG, struct('EyeThreshold', 0.99));

            testCase.verifyEqual(result.etc.alz.eyeICA.decomposition.etc.ic_classification.ICLabel.version, ...
                'default');
            testCase.verifyEqual(result.etc.ic_classification.ICLabel.version, 'default');
        end

        function removeComponentsClassifiesWithTheDefaultNetworkToo(testCase)
        %REMOVECOMPONENTSCLASSIFIESWITHTHEDEFAULTNETWORKTOO  Its own
        %   decomposition, and an existing one without a classification.
            EEG = testCase.recording();

            decomposed = RemoveComponents(EEG, struct('components', []));
            testCase.verifyEqual(decomposed.etc.ic_classification.ICLabel.version, 'default');

            unclassified = decomposed;
            unclassified.etc = rmfield(unclassified.etc, 'ic_classification');
            classified = RemoveComponents(unclassified, struct('components', []));
            testCase.verifyEqual(classified.etc.ic_classification.ICLabel.version, 'default');
        end

        function aStoredBetaClassificationIsRedoneOnTheSameDecomposition(testCase)
        %ASTOREDBETACLASSIFICATIONISREDONEONTHESAMEDECOMPOSITION  A node made
        %   before the switch carries a decomposition classified by ICLabel's
        %   beta network. Recalculating it keeps the decomposition (ICA is not
        %   seeded, so a new one would differ) and classifies it again with
        %   the default network.
            EEG = testCase.recording();
            first = AutoEyeICA(EEG, struct('EyeThreshold', 0.99));
            stored = first.etc.alz.eyeICA.decomposition;
            stored.etc.ic_classification.ICLabel.version = 'beta';
            stored.etc.ic_classification.ICLabel.classifications(:) = 0;   % visibly not ICLabel's

            TransTools.IcaCache('clear');
            TransTools.IcaCache('put', stored.key, stored);
            again = AutoEyeICA(EEG, struct('EyeThreshold', 0.99));

            redone = again.etc.alz.eyeICA.decomposition;
            testCase.verifyEqual(redone.icaweights, stored.icaweights, 'The decomposition is kept.');
            testCase.verifyEqual(redone.etc.ic_classification.ICLabel.version, 'default');
            testCase.verifyEqual(redone.etc.ic_classification.ICLabel.classifications, ...
                first.etc.alz.eyeICA.decomposition.etc.ic_classification.ICLabel.classifications, ...
                'AbsTol', 1e-6, 'Classified again, as a fresh run classifies it.');
        end

        function theSameDataGiveTheSameComponentsInAnotherSession(testCase)
        %   The cache is what a new session does not have, and the session's
        %   own random numbers are wherever its earlier work left them.
            EEG = testCase.recording();
            first = AutoEyeICA(EEG, struct('EyeThreshold', 0.99));
            TransTools.IcaCache('clear');
            rand(1, 1234); %#ok<RAND> moves the session's random numbers on

            second = AutoEyeICA(EEG, struct('EyeThreshold', 0.99));

            testCase.verifyEqual(TransTools.IcaCache('hits'), 0, 'Decomposed again, not reused.');
            testCase.verifyEqual(second.etc.alz.eyeICA.decomposition.icaweights, ...
                first.etc.alz.eyeICA.decomposition.icaweights);
            testCase.verifyEqual(second.etc.alz.eyeICA.decomposition.seed, ...
                first.etc.alz.eyeICA.decomposition.seed);
            testCase.verifyEqual(second.etc.alz.eyeICA.decomposition.etc, ...
                first.etc.alz.eyeICA.decomposition.etc, 'ICLabel''s classification as well.');
        end

        function theSessionsOwnRandomNumbersAreLeftAlone(testCase)
            EEG = testCase.recording();
            before = rng(42);
            testCase.addTeardown(@() rng(before));
            expected = rand(1, 3);
            rng(42);
            AutoEyeICA(EEG, struct('EyeThreshold', 0.99));
            testCase.verifyEqual(rand(1, 3), expected);
        end

        function anAverageIsRefused(testCase)
            EEG = testCase.recording();
            EEG.DataFormat = 'Averaged';
            testCase.verifyError(@() AutoEyeICA(EEG, struct('EyeThreshold', 0.99)), 'Alakazam:AutoEyeICA');
            testCase.verifyError(@() RemoveComponents(EEG, struct('components', 1)), 'Alakazam:RemoveComponents');
            testCase.verifyError(@() AutoGEDAI(EEG, struct()), 'Alakazam:AutoGEDAI');
        end

        function redecomposeForcesAFreshDecomposition(testCase)
            EEG = testCase.recording();
            first = AutoEyeICA(EEG, struct('EyeThreshold', 0.99));

            forced = AutoEyeICA(EEG, struct('EyeThreshold', 0.99, 'Redecompose', true));

            testCase.verifyEqual(TransTools.IcaCache('hits'), 0);
            testCase.verifyNotEqual(forced.etc.alz.eyeICA.decomposition.icaweights, ...
                first.etc.alz.eyeICA.decomposition.icaweights);
        end
    end

    methods (Test)
        function withoutFastIcaItRunsInfomaxWithoutADialog(testCase)
        %WITHOUTFASTICAITRUNSINFOMAXWITHOUTADIALOG  FastICA is installed at
        %   startup, but only when its download works. Without it AutoEyeICA
        %   called pop_runica with no options, which opens EEGLAB's ICA dialog
        %   in the middle of the step. It has to run extended Infomax, as the
        %   manual says, and record runica, which the data-quality report
        %   cites. A watchdog closes any dialog after a minute, so the old
        %   behaviour fails here rather than hanging the suite.
            testCase.addTeardown(@path, path());
            for found = reshape(cellstr(which('fastica', '-all')), 1, [])
                rmpath(fileparts(found{1}));
            end
            testCase.assertEmpty(which('fastica'), 'FastICA could not be taken off the path.');

            before = findall(groot, 'Type', 'figure');
            seen = containers.Map({'dialog'}, {false});
            watchdog = timer('StartDelay', 60, 'TimerFcn', @(~, ~) closeNewFigures(before, seen));
            testCase.addTeardown(@() delete(watchdog));
            start(watchdog);
            [printed, out] = printedBy(@() AutoEyeICA(testCase.recording(), ...
                struct('EyeThreshold', 0.99, 'Redecompose', true)));
            stop(watchdog);

            testCase.verifyFalse(seen('dialog'), 'AutoEyeICA opened a dialog.');
            testCase.verifyEqual(out.etc.alz.eyeICA.decomposition.icatype, 'runica');
            testCase.verifySubstring(printed, 'FastICA is not installed', ...
                'The fallback should say so, and how FastICA is had.');
            testCase.verifySubstring(lower(printed), 'extended', ...
                'runica should run extended Infomax, as the manual says.');
        end
    end

    methods (Access = private)
        function EEG = recording(~)
        %RECORDING  Sixteen 10-5 channels of mixed super-Gaussian sources: enough
        %   independent structure for FastICA to converge, and named so that
        %   AutoEyeICA finds template positions for every channel.
            rng(4);
            labels = {'Fz', 'Cz', 'Pz', 'Oz', 'C3', 'C4', 'F3', 'F4', 'P3', 'P4', ...
                      'O1', 'O2', 'T7', 'T8', 'FC1', 'FC2'};
            n = numel(labels);
            nT = 6000;
            sources = sign(randn(n, nT)) .* (-log(rand(n, nT)));
            EEG = eeg_emptyset();
            EEG.data = single(5 * randn(n) * sources);
            EEG.srate = 250;
            EEG.nbchan = n;
            EEG.pnts = nT;
            EEG.trials = 1;
            EEG.xmin = 0;
            EEG.xmax = (nT - 1) / EEG.srate;
            EEG.chanlocs = struct('labels', labels);
            EEG = eeg_checkset(EEG);
            EEG.File = fullfile(tempdir, 'aut_recording.mat');
            EEG.DataFormat = 'CONTINUOUS';
            EEG.times = (0:nT - 1) / EEG.srate;
        end
    end
end

% ======================================================================= %
function closeNewFigures(before, seen)
%CLOSENEWFIGURES  The watchdog: note and close any figure opened since BEFORE
%   (a dialog nobody can answer), which ends the wait it holds.
    opened = setdiff(findall(groot, 'Type', 'figure'), before);
    if ~isempty(opened)
        seen('dialog') = true; %#ok<NASGU>  a containers.Map: the case's own record
        delete(opened);
    end
end

function [printed, result] = printedBy(call) %#ok<INUSD>  called inside evalc
%PRINTEDBY  What CALL prints to the command window, and what it returns.
    result = [];
    printed = evalc('result = call();');
end
