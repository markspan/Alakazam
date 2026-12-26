classdef ComponentDipolesTest < matlab.unittest.TestCase
%COMPONENTDIPOLESTEST  The dipole per ICA component, and the selector that
%   shows how much of each component's map it leaves unexplained.
%
%   What a dipole must explain is checked on scalp maps that known dipoles
%   made. The rest is the contract the selector depends on: a value per
%   component, or none and the reason, and never an exception. A dialog that
%   fails to open because a dipole could not be fitted would be a bad trade
%   for a diagnostic.
%
%   Run with: runtests('tests/ComponentDipolesTest.m').
%
%   See also COMPONENTDIPOLES, REMOVECOMPONENTSDIALOG, TEMPLATEHEADTEST.

    methods (TestClassSetup)
        function addSourceToPath(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            for p = {fullfile(root, 'src', 'Support'), ...
                     fullfile(root, 'src'), fullfile(root, 'src', 'Transformations'), ...
                     fullfile(root, 'src', 'Transformations', 'RemoveComponents')}
                testCase.applyFixture(matlab.unittest.fixtures.PathFixture(p{1}));
            end
        end
    end

    methods (Test)
        function withoutADecompositionThereIsNoValueButAReason(testCase)
        %   RemoveComponents guarantees a decomposition before calling this,
        %   but the function is callable on its own.
            [rv, why] = ComponentDipoles(struct('icaweights', [], 'icachansind', []));

            testCase.verifyEmpty(rv);
            testCase.verifySubstring(why, 'no ICA decomposition');
        end

        function withoutFieldTripThereIsNoValueButAReason(testCase)
        %   An empty home folder, where no installed FieldTrip is found.
            profile = getenv('USERPROFILE');
            before = path;
            restore = onCleanup(@() cellfun(@feval, {@() path(before), @() setenv('USERPROFILE', profile)}));
            folders = strsplit(before, pathsep);
            fieldTrip = folders(contains(folders, 'fieldtrip', 'IgnoreCase', true));
            if ~isempty(fieldTrip)
                rmpath(fieldTrip{:});
            end
            setenv('USERPROFILE', testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture()).Folder);
            testCase.assumeEmpty(which('ft_defaults'), 'There is a FieldTrip in a folder of another name.');

            [rv, why] = ComponentDipoles(withMaps({'Fz', 'Cz', 'Pz', 'Oz'}, eye(4)));

            testCase.verifyEmpty(rv);
            testCase.verifySubstring(why, 'FieldTrip');
        end

        function channelsWithoutAPositionGiveNoValueButAReason(testCase)
            FieldTripFixtures.require(testCase);
            [rv, why] = ComponentDipoles(withMaps({'a', 'b', 'c', 'd'}, eye(4)));

            testCase.verifyEmpty(rv);
            testCase.verifySubstring(why, 'electrode template');
        end

        function tooFewChannelsToTellGiveNoValueButAReason(testCase)
        %   A dipole has six parameters and the average reference takes one,
        %   so on seven channels it fits any map.
            FieldTripFixtures.require(testCase);
            [rv, why] = ComponentDipoles(withMaps({'Fz', 'Cz', 'Pz', 'C3', 'C4', 'O1', 'O2', 'EOG'}, eye(8)));

            testCase.verifyEmpty(rv);
            testCase.verifySubstring(why, '7 channels');
        end
    end

    methods (Test, TestTags = {'Slow'})
        function aMapThatOneDipoleMadeLeavesNothingOver(testCase)
        %   Five dipoles and one map of noise. The channels are not in the
        %   template's order or spelling, one of them is an EOG, and one map
        %   has another reference.
            FieldTripFixtures.require(testCase);
            labels = {'O2', 'fz', 'EOG1', 'Cz', 'Pz', 'C3', 'C4', 'F3', 'F4', 'P3', 'P4', ...
                'O1', 'T7', 'T8', 'F7', 'F8', 'P7', 'P8', 'FP1', 'Fp2'};
            positions = [-40 -20 50; 0 -80 10; 35 40 20; -50 -40 -5; 10 0 40];
            moments = [1 0 0; 0 1 0; 0 0 1; 1 1 0; 0.3 -0.5 1];
            [maps, placed] = mapsOfDipoles(labels, positions, moments);
            noise = zeros(numel(labels), 1);
            noise(placed) = randn(RandStream('twister', 'Seed', 1), numel(placed), 1);
            maps = [maps, noise];
            maps(:, 2) = maps(:, 2) + 0.7;
            maps(strcmp(labels, 'EOG1'), :) = 5;

            [rv, why] = ComponentDipoles(withMaps(labels, maps));

            testCase.verifyEmpty(why);
            testCase.assertSize(rv, [6 1]);
            testCase.verifyLessThan(rv(1:5), 1e-4);
            testCase.verifyGreaterThan(rv(6), 0.3);
        end

        function everyComponentOfADecompositionGetsAValue(testCase)
        %   A real ICA, of noise, through the same path as a recording. Every
        %   map has a dipole that fits it best.
            FieldTripFixtures.require(testCase);
            testCase.assumeNotEmpty(which('pop_runica'), 'EEGLAB is not installed.');
            EEG = decomposedNoise();

            [rv, why] = ComponentDipoles(EEG);

            testCase.verifyEmpty(why);
            testCase.assertSize(rv, [size(EEG.icaweights, 1), 1]);
            testCase.verifyTrue(all(rv >= 0 & rv <= 1), ...
                'Residual variance must be a fraction in [0, 1], for every component.');
        end

        function theSelectorSaysWhyTheColumnIsBlank(testCase)
            seen = testCase.openSelector([], 'FieldTrip, which fits the dipoles, is not installed.', randn(2, 2750));

            testCase.verifySubstring(seen.Text, 'FieldTrip, which fits the dipoles, is not installed.');
            testCase.verifyEqual(seen.Column, {''; ''});
        end

        function theSelectorExplainsNothingThatWentWell(testCase)
            seen = testCase.openSelector([0.07; NaN], '', randn(2, 2750));

            testCase.verifyThat(seen.Text, ~matlab.unittest.constraints.ContainsSubstring('blank here'));
            testCase.verifyEqual(seen.Column, {'7'; 'no fit'});
        end

        function theTimeCourseOfShortEpochsIsShown(testCase)
        %   One-second epochs: there are no ten seconds to show.
            seen = testCase.openSelector([0.07; 0.2], '', randn(2, 250, 20));

            testCase.verifyTrue(any(strcmp(seen.Titles, 'Activation (first 10 s)')), strjoin(seen.Titles, ' | '));
        end
    end

    methods (Access = private)
        function seen = openSelector(testCase, rv, why, activations)
        %OPENSELECTOR  What the selector shows for two components: its text,
        %   its Dipole RV column and the titles of its plots. A timer reads
        %   them and presses Cancel.
            testCase.assumeNotEmpty(which('topoplot'), 'EEGLAB is not installed.');
            try
                delete(uifigure('Visible', 'off'));
            catch ME
                testCase.assumeFail(['A uifigure could not be created here: ' ME.message]);
            end
            locs = TransTools.TemplateScalpLocs(struct('labels', {'Fz', 'Cz', 'Pz', 'Oz'}), ...
                TransTools.Template1005File('Alakazam:ComponentDipolesTest'));
            classes = struct('classes', {{'Brain', 'Eye'}}, 'classifications', [0.9 0.1; 0.2 0.8]);
            hand = timer('StartDelay', 1, 'Period', 1, 'ExecutionMode', 'fixedSpacing', ...
                'TasksToExecute', 60, 'UserData', [], 'TimerFcn', @(t, ~) readAndCancel(t));
            testCase.addTeardown(@() delete(hand));
            start(hand);
            RemoveComponentsDialog(classes, randn(4, 2), locs, activations, 250, rv, why);
            stop(hand);
            seen = hand.UserData;
            testCase.assertNotEmpty(seen, 'The selector was never read.');
        end
    end
end

% ======================================================================= %
function EEG = withMaps(labels, maps)
%WITHMAPS  A dataset with MAPS (channels x components) as its decomposition.
    EEG = struct('icaweights', pinv(maps), 'icasphere', eye(numel(labels)), 'icawinv', maps, ...
        'icachansind', 1:numel(labels), 'nbchan', numel(labels), 'chanlocs', struct('labels', labels));
end

function [maps, placed] = mapsOfDipoles(labels, positions, moments)
%MAPSOFDIPOLES  The scalp map of each dipole, over all LABELS, with zero where
%   a channel has no place on the head. PLACED are the rows that have one.
    [elec, headmodel] = TransTools.TemplateHead(labels, 'Alakazam:ComponentDipolesTest');
    [~, headmodel, elec] = evalc('ft_prepare_vol_sens(headmodel, elec)'); %#ok<ASGLU> used in evalc
    [~, placed] = ismember(lower(elec.label), lower(labels));
    maps = zeros(numel(labels), size(positions, 1));
    for k = 1:size(positions, 1)
        map = ft_compute_leadfield(positions(k, :), elec, headmodel) * moments(k, :)';
        maps(placed, k) = map / max(abs(map));
    end
end

function EEG = decomposedNoise()
%DECOMPOSEDNOISE  Twenty seconds of noise on twelve channels, and its ICA,
%   with positions filled in as RemoveComponents has them.
    keep = {'Fz', 'Cz', 'Pz', 'C3', 'C4', 'F3', 'F4', 'P3', 'P4', 'O1', 'O2', 'T7'};
    EEG = eeg_emptyset();
    EEG.srate  = 250;
    EEG.nbchan = numel(keep);
    EEG.trials = 1;
    EEG.data   = randn(RandStream('twister', 'Seed', 3), numel(keep), 250 * 20);
    EEG.pnts   = size(EEG.data, 2);
    EEG.xmin   = 0;
    EEG.xmax   = (EEG.pnts - 1) / EEG.srate;
    EEG.chanlocs = struct('labels', keep);
    EEG = TransTools.FillChanlocs(EEG, 'Alakazam:ComponentDipolesTest', ...
        TransTools.Template1005File('Alakazam:ComponentDipolesTest'));
    % Wrapped for the same reason production wraps it: runica leaves the RNG
    % in legacy mode, and an unwrapped call here failed fifty-two later tests
    % in the same process.
    EEG = evalcQuiet(@() TransTools.WithRestoredRng(@() ...
        pop_runica(EEG, 'icatype', 'runica', 'extended', 1, 'verbose', 'off')));
    EEG.icachansind = 1:numel(keep);
end

function readAndCancel(hand)
%READANDCANCEL  Read the open selector, and press Cancel at the tick after: a
%   tick can come while the dialog is being built, and the spectrum is the
%   last thing it draws.
    fig = findall(groot, 'Type', 'figure', 'Name', 'Remove ICA components');
    titles = arrayfun(@(a) string(a.Title.String), findall(fig, 'Type', 'axes'));
    if isempty(findall(findall(fig, 'Type', 'axes'), 'Type', 'line')) || ~any(titles == "Power spectrum")
        return;
    end
    if ~isempty(hand.UserData)
        button = findall(fig, 'Type', 'uibutton', 'Text', 'Cancel');
        button(1).ButtonPushedFcn(button(1), []);
        return;
    end
    labels = findall(fig, 'Type', 'uilabel');
    table = findall(fig, 'Type', 'uitable');
    hand.UserData = struct('Text', strjoin({labels.Text}, newline), 'Column', {table.Data(:, strcmp(table.ColumnName, 'Dipole RV %'))}, ...
        'Titles', {cellstr(titles)});
end

function out = evalcQuiet(fn)
%EVALCQUIET  Run FN with its console narration swallowed. runica prints a
%   screenful per training block; errors still propagate through evalc.
    assert(isa(fn, 'function_handle'));   % also keeps fn visibly used
    out = [];                             % evalc hides the assignment below
    evalc('out = fn();');
end
