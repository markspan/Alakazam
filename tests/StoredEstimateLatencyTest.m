classdef (TestTags = {'Slow'}) StoredEstimateLatencyTest < matlab.unittest.TestCase
%STOREDESTIMATELATENCYTEST  A stored source estimate is drawn at the latency it
%   belongs to, in the 3-D view and in the report's snapshots.
%
%   Both index the estimate by the dataset's own samples, so one stored for a
%   window or at a lower rate (Source Estimate stores at 200 Hz unless told
%   otherwise) would show the map of another moment. They have to compute it
%   instead, and use what is stored when it holds the whole epoch at the
%   dataset's own rate.
%
%   The stored values here are made up, 1000 plus the number of the sample they
%   belong to, so a map shows which estimate it was drawn from.
%
%   Needs FieldTrip (its template head and cortical sheet); skips without it.
%   Tagged slow: half a minute, for real estimates and rendered pictures.
%
%   Run with: runtests('tests/StoredEstimateLatencyTest.m').
%
%   See also BRAIN3DVIEW, GENERATESOURCEESTIMATEREPORTASSETS, SOURCECACHE.LOOKUP.

    properties (Constant)
        Labels = {'Fz', 'Cz', 'Pz', 'Oz', 'Fp1', 'Fp2', 'F3', 'F4', ...
                  'C3', 'C4', 'P3', 'P4', 'O1', 'O2', 'T7', 'T8'}
        Sheet = 5124
    end

    properties
        EEG         % an average of 21 samples, 10 ms apart, two bins
        Computed    % its dSPM, vertices x samples x bins, computed here
        Resolved    % the forward model's channels
    end

    methods (TestClassSetup)
        function addSourceToPath(testCase)
            src = fullfile(fileparts(fileparts(mfilename('fullpath'))), 'src');
            for p = {src, fullfile(src, 'Support'), fullfile(src, 'Views'), ...
                    fullfile(src, 'Reports'), fullfile(src, 'Transformations')}
                testCase.applyFixture(matlab.unittest.fixtures.PathFixture(p{1}));
            end
        end

        function computeTheEstimate(testCase)
            FieldTripFixtures.require(testCase);
            labels = StoredEstimateLatencyTest.Labels;
            rng(11);
            EEG = struct('id', 'Brain3D', 'File', 'stored-estimate-latency.mat', ...
                'DataFormat', 'Averaged', 'DataType', 'TIMEDOMAIN', ...
                'chanlocs', struct('labels', labels), 'times', 0:10:200, ...
                'data', randn(numel(labels), 21, 2), ...
                'bindesc', struct('index', {1, 2}, 'label', {'Target', 'Standard'}));
            EEG = TransTools.ResolveScalpDistribution(EEG, 'Alakazam:Brain3D');
            [leadfield, ~, testCase.Resolved, elec, headmodel] = FieldTripFixtures.quietly(@() ...
                TransTools.BuildSourceForwardModel({EEG.ScalpChanlocs.labels}, testCase.Sheet));
            [~, order] = ismember(lower(testCase.Resolved), lower({EEG.ScalpChanlocs.labels}));
            scalp = EEG.data(EEG.ScalpHasPos, :, :);
            for b = 1:2
                testCase.Computed(:, :, b) = FieldTripFixtures.quietly(@() TransTools.InverseSolution( ...
                    scalp(order, :, b), leadfield, elec, headmodel, 'mne'));
            end
            testCase.EEG = EEG;
        end
    end

    methods (Test)
        function theViewComputesWhatALowerRateCannotShow(testCase)
            drawn = testCase.drawnAt(testCase.withStored(1:2:21), 60);
            testCase.verifyEqual(drawn, testCase.Computed(:, 7, 1), 'RelTol', 1e-9, ...
                'The map at 60 ms, and not the seventh one stored, which is that of 120 ms.');
        end

        function theViewComputesWhatAWindowCannotShow(testCase)
            drawn = testCase.drawnAt(testCase.withStored(6:16), 60);
            testCase.verifyEqual(drawn, testCase.Computed(:, 7, 1), 'RelTol', 1e-9, ...
                'The map at 60 ms, and not the seventh one stored, which is that of 110 ms.');
        end

        function theViewUsesAnEstimateOfTheWholeEpoch(testCase)
            drawn = testCase.drawnAt(testCase.withStored(1:21), 60);
            testCase.verifyEqual(drawn, repmat(1007, numel(drawn), 1), 'What was stored for the seventh sample.');
        end

        function theReportComputesWhatALowerRateCannotShow(testCase)
            assets = testCase.reportOn(testCase.withStored(1:2:21));
            testCase.verifyEqual({assets.BinLabel}, {'Target', 'Standard'}, 'Both bins are in the report.');
            testCase.verifyEqual({assets.MethodLabel}, repmat({'dSPM (noise-normalised)'}, 1, 2));
        end

        function theReportUsesAnEstimateOfTheWholeEpoch(testCase)
            assets = testCase.reportOn(testCase.withStored(1:21));
            testCase.verifyEqual({assets.MethodLabel}, repmat({'stored'}, 1, 2));
        end

        function theNextReportUsesWhatThisOneComputed(testCase)
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            file = fullfile(folder, 'grand.mat');
            stored = testCase.withStored(1:2:21);
            saveEegCache(file, stored);
            testCase.reportOn(stored, file);

            kept = load(file, 'EEG').EEG;
            testCase.verifyNumElements(kept.sourceEstimate, 1, 'In place of the coarser one: the settings are the same.');
            testCase.verifyEqual(kept.sourceEstimate.values, testCase.Computed, 'RelTol', 1e-9);
            kept.sourceEstimate.info(1).scaleLabel = 'kept';
            assets = testCase.reportOn(kept);
            testCase.verifyEqual(assets(1).MethodLabel, 'kept');
        end
    end

    methods (Access = private)
        function EEG = withStored(testCase, samples)
        %WITHSTORED  The average with an estimate stored for SAMPLES of its epoch.
            EEG = testCase.EEG;
            settings = struct('SourceSpace', testCase.Sheet, 'Method', 'mne', 'Orientation', 'magnitude');
            EEG.sourceEstimate = struct( ...
                'values', repmat(1000 + samples, size(testCase.Computed, 1), 1, 2), ...
                'times', EEG.times(samples), 'bins', {{EEG.bindesc.label}}, 'vertexLabels', {{}}, ...
                'info', repmat(struct('residualVariance', 0.1, 'scaleLabel', 'stored', 'scaleNote', '', ...
                    'lambda', NaN), 1, 2), ...
                'key', SourceCache.Key(testCase.Resolved, settings), ...
                'dataFingerprint', SourceCache.Fingerprint(EEG));
        end

        function values = drawnAt(testCase, EEG, latency)
        %DRAWNAT  What the 3-D view draws at LATENCY in its dSPM mode.
            fig = uifigure('Visible', 'off');
            testCase.addTeardown(@() delete(fig));
            view = FieldTripFixtures.quietly(@() Brain3DView(fig, EEG));
            view.ModeDropdown.Value = 'mne';
            FieldTripFixtures.quietly(@() view.ModeDropdown.ValueChangedFcn(view.ModeDropdown, []));
            testCase.assertEqual(char(view.Mode), 'mne', 'The view did not switch.');
            view.redraw(latency);
            brain = findobj(view.Axes, 'Type', 'patch');
            values = double(brain.FaceVertexCData(:));
        end

        function assets = reportOn(testCase, EEG, file)
        %REPORTON  The report's snapshots of EEG as a grand average, cached in FILE.
            if nargin < 3
                file = '';
            end
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            entries = struct('datasetType', 'grand_average', 'EEG', EEG, 'file', file);
            assets = FieldTripFixtures.quietly(@() ...
                generateSourceEstimateReportAssets(entries, fullfile(folder, 'images'), {'mne'}));
        end
    end
end
