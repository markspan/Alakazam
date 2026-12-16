classdef AutoEyeICAOptionsTest < matlab.unittest.TestCase
%AUTOEYEICAOPTIONSTEST  AutoICA's options beyond the eye threshold: EOG
%   channels in the decomposition, a threshold per ICLabel class, and the
%   data's rank; and that settings saved before them run as they did.
%
%   Needs EEGLAB, FastICA and ICLabel, as AutoEyeICACacheTest does.
%
%   Run with: runtests('tests/AutoEyeICAOptionsTest.m').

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
            end
            testCase.assumeTrue(~isempty(which('pop_select')), 'EEGLAB is not available.');
            testCase.assumeTrue(~isempty(which('fastica')), 'FastICA is not available.');
            testCase.assumeTrue(~isempty(which('iclabel')), 'ICLabel is not available.');
        end
    end

    methods (TestMethodSetup)
        function emptyTheCache(~)
            TransTools.IcaCache('clear');
        end
    end

    methods (Test)
        function oldSettingsLeaveTheEogChannelsOut(testCase)
            EEG = recording();
            out = quietly(@() AutoEyeICA(EEG, struct('EyeThreshold', 0.9)));
            eog = find(startsWith({EEG.chanlocs.labels}, {'LO', 'IO'}));
            testCase.verifyEmpty(intersect(out.icachansind, eog), 'EOG channels are not decomposed by default.');
            testCase.verifyEqual(out.data(eog, :), EEG.data(eog, :), 'and come back unchanged.');
            testCase.verifyFalse(out.etc.alz.eyeICA.includedEOG);
            testCase.verifyEqual(out.etc.alz.eyeICA.thresholds, struct('Eye', 0.9), ...
                'Only the eye class is removed, as before.');
        end

        function eogChannelsCanBeDecomposedWithTheScalp(testCase)
            EEG = recording();
            out = quietly(@() AutoEyeICA(EEG, struct('EyeThreshold', 0.9, 'IncludeEOG', true)));
            eog = find(startsWith({EEG.chanlocs.labels}, {'LO', 'IO'}));
            testCase.verifyEqual(intersect(out.icachansind, eog), eog);
            testCase.verifyTrue(out.etc.alz.eyeICA.includedEOG);
            testCase.verifyTrue(all(ismember({'LO1', 'IO2'}, out.etc.alz.eyeICA.channels)));
            testCase.verifyTrue(all(arrayfun(@(c) isfinite(c.X), out.chanlocs(eog))), ...
                'The EOG channels get positions from the cap385 template.');
        end

        function averageReferencedDataGetOneComponentFewer(testCase)
            EEG = recording();
            EEG.data = EEG.data - mean(EEG.data, 1);    % average reference: rank n - 1
            out = quietly(@() AutoEyeICA(EEG, struct('EyeThreshold', 0.9, 'IncludeEOG', true)));
            n = numel(EEG.chanlocs);
            testCase.verifyEqual(out.etc.alz.eyeICA.rank, n - 1);
            testCase.verifyEqual(out.etc.alz.eyeICA.nComponents, n - 1);
            plain = quietly(@() AutoEyeICA(recording(), struct('EyeThreshold', 0.9, 'IncludeEOG', true)));
            testCase.verifyEqual(plain.etc.alz.eyeICA.rank, n, 'Full-rank data keep every component.');
        end

        function eachClassIsRemovedAboveItsOwnThreshold(testCase)
            EEG = recording();
            first = quietly(@() AutoEyeICA(EEG, struct('EyeThreshold', 1)));   % removes nothing
            d = first.etc.alz.eyeICA.decomposition;
            classes = d.etc.ic_classification.ICLabel.classes;
            probs = d.etc.ic_classification.ICLabel.classifications;
            muscle = double(probs(:, strcmpi(classes, 'Muscle')));   % ICLabel's are single
            threshold = median(muscle);

            out = quietly(@() AutoEyeICA(EEG, struct('EyeThreshold', 1, 'MuscleThreshold', threshold)));
            removed = out.etc.alz.eyeICA.removed;
            testCase.verifyEqual(removed, find(muscle > threshold)');
            testCase.assertNotEmpty(removed);
            testCase.verifyEqual(unique(out.etc.alz.eyeICA.removedClass), {'Muscle'});
            testCase.verifyEqual(out.etc.alz.eyeICA.classProbabilities, muscle(removed)', 'AbsTol', 1e-12);
            testCase.verifyEqual(out.etc.alz.eyeICA.thresholds, struct('Muscle', threshold));
            testCase.verifyEqual(TransTools.IcaCache('hits'), 1, 'The same decomposition, pruned differently.');
        end
    end
end

% ======================================================================= %
function EEG = recording()
%RECORDING  Sixteen 10-5 scalp channels and four EOG channels (LO1, LO2, IO1,
%   IO2) of mixed super-Gaussian sources, as AutoEyeICACacheTest's.
    rng(4);
    labels = {'Fz', 'Cz', 'Pz', 'Oz', 'C3', 'C4', 'F3', 'F4', 'P3', 'P4', ...
              'O1', 'O2', 'T7', 'T8', 'FC1', 'FC2', 'LO1', 'LO2', 'IO1', 'IO2'};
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
    EEG.File = fullfile(tempdir, 'aut_options.mat');
    EEG.DataFormat = 'CONTINUOUS';
    EEG.times = (0:nT - 1) / EEG.srate;
end

function out = quietly(run)
    [~, out] = evalc('run()');
end
