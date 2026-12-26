classdef ExportLeftOutTest < matlab.unittest.TestCase
%EXPORTLEFTOUTTEST  An export that had to do without a part says which, and why.
%
%   A part that fails must not cost the rest of the report, and was left out
%   without a word. The real export methods (MethodCopy) run on a fake app,
%   with functions that fail in the place of the parts.
%
%   Run with: runtests('tests/ExportLeftOutTest.m').
%
%   See also LEFTOUTNOTE, FAKEAPP, METHODCOPY.

    properties
        Folder   % the exports, the reports and the message that closes one
    end

    methods (TestClassSetup)
        function addSourceToPath(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            for p = {fullfile(root, 'src'), fullfile(root, 'src', 'Support'), fullfile(root, 'src', 'IO'), ...
                     fullfile(root, 'src', 'Reports'), fullfile(root, 'src', 'Transformations'), ...
                     fullfile(root, 'src', 'Transformations', 'Average'), fullfile(root, 'src', 'Transformations', 'Measure'), ...
                     fullfile(root, 'tests', 'fixtures')}
                testCase.applyFixture(matlab.unittest.fixtures.PathFixture(p{1}));
            end
        end
    end

    methods (TestMethodSetup)
        function standInForTheWindows(testCase)
            testCase.Folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            testCase.applyFixture(matlab.unittest.fixtures.SuppressedWarningsFixture('MATLAB:dispatcher:nameConflict'));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(testCase.Folder));
            testCase.standIn('uiputfile', '[name, folder] = uiputfile(varargin)', ...
                sprintf('name = ''out.csv''; folder = ''%s'';', [testCase.Folder filesep]));
            testCase.standIn('infoDialog', 'infoDialog(text, varargin)', ...
                sprintf('writelines(string(text), ''%s'');', fullfile(testCase.Folder, 'message.txt')));
            testCase.standIn('beginBusy', '[restore, set] = beginBusy(varargin)', ...
                'restore = onCleanup(@() []); set = @(varargin) [];');
            testCase.standIn('renderQuartoReport', '[file, why] = renderQuartoReport(varargin)', ...
                'file = ''report.html''; why = '''';');
        end
    end

    methods (Test)
        function theMeasurementsExportNamesThePartsThatFailed(testCase)
            testCase.standIn('generateSourceEstimateReportAssets', ...
                'assets = generateSourceEstimateReportAssets(varargin)', 'error(''test:x'', ''no head model'');');
            testCase.standIn('grandAveragesForReport', ...
                'nodes = grandAveragesForReport(varargin)', 'error(''test:x'', ''no waveforms'');');
            app = testCase.app('collectMeasurementEntries', @() withFiles(ReportFixtures.erpEntries()));

            message = testCase.export('onExportMeasurements', app);

            testCase.verifySubstring(message, 'Exported');
            testCase.verifySubstring(message, 'the source estimates: no head model');
            testCase.verifySubstring(message, 'the grand averages'' waveforms: no waveforms');
            testCase.verifySubstring(message, 'the scores of single trials: nothing to collect');
        end

        function theSpectralExportNamesThePartsThatFailed(testCase)
            testCase.standIn('exportSpectraCSV', 'exportSpectraCSV(varargin)', 'error(''test:x'', ''no spectra'');');
            app = testCase.app('collectSpectralEntries', @() withFiles(ReportFixtures.spectralEntries()));

            message = testCase.export('onExportSpectral', app);

            testCase.verifySubstring(message, 'Exported');
            testCase.verifySubstring(message, 'the spectra: no spectra');
            testCase.verifySubstring(message, 'the coherence over time: nothing to collect');
        end

        function anExportWithEverythingSaysNothingOfTheKind(testCase)
            testCase.standIn('generateSourceEstimateReportAssets', ...
                'assets = generateSourceEstimateReportAssets(varargin)', 'assets = [];');
            app = testCase.app('collectMeasurementEntries', @() withFiles(ReportFixtures.erpEntries()));
            app.collectEntriesWithField = @(~) [];

            message = testCase.export('onExportMeasurements', app);

            testCase.verifySubstring(message, 'Exported');
            testCase.verifyThat(message, ~matlab.unittest.constraints.ContainsSubstring('left out'));
        end

        function theQualityExportAndItsReportNameTheRecordingLeftOut(testCase)
            app = testCase.app('collectDataQualityEntries', @(~) deal(qualityEntries(), {'S_03: too few trials'}));

            message = testCase.export('onExportDataQuality', app);

            testCase.verifySubstring(message, 'S_03: too few trials');
            testCase.verifySubstring(message, 'the scores of single trials: nothing to collect');
            report = dir(fullfile(testCase.Folder, '**', 'data_quality_*.qmd'));
            testCase.assertNumElements(report, 1);
            text = fileread(fullfile(report.folder, report.name));
            testCase.verifySubstring(text, '**Left out of this report:**');
            testCase.verifySubstring(text, '- S\_03: too few trials');
        end

        function aRecordingThatCannotBeDescribedIsNamed(testCase)
        %   S01 can be, S02's epochs are gone and S03 has a single trial.
            tree = LinkedTree();
            averages = cell(1, 3);
            for s = 1:3
                name = sprintf('S%02d', s);
                root = tree.add(name, '', testCase.saved(name, makeTestEEG('trials', 1, 'DataFormat', 'CONTINUOUS'), 'Raw'));
                epoched = makeTestEEG('trials', 8, 'nbchan', 2);
                epoched.bindesc = struct('label', 'A', 'index', 1, 'trials', 1:8);
                averaged = Average(epoched, struct('Param', 'Init'));
                if s == 3
                    epoched.data = epoched.data(:, :, 1);
                    epoched.trials = 1;
                end
                parent = root;
                if s ~= 2
                    parent = tree.add('DefineBins', root, testCase.saved([name '_bins'], epoched, 'DefineBins'));
                end
                averages{s} = testCase.saved([name '_average'], averaged, 'Average');
                tree.add('Average', parent, averages{s});
            end
            MethodCopy.make(testCase.Folder, '@Alakazam', 'collectDataQualityEntries', 'collectCopy');
            rehash;
            app = FakeApp(struct('Workspace', struct('Tree', tree, 'groupFor', @(~) '', 'sessionFor', @(~) '')));

            [entries, leftOut] = collectCopy(app, averages);

            testCase.verifyEqual({entries.subject}, {'S01'});
            testCase.assertNumElements(leftOut, 2);
            testCase.verifyTrue(startsWith(leftOut{1}, 'S02: the epochs'), leftOut{1});
            testCase.verifyTrue(startsWith(leftOut{2}, 'S03: ') && contains(leftOut{2}, 'more than one trial'), leftOut{2});
        end
    end

    methods (Access = private)
        function app = app(testCase, collector, collect)
        %APP  An app whose COLLECTOR method is COLLECT, and in which looking
        %   for any other kind of result fails.
            app = FakeApp(struct('MainFigure', [], 'Plotter', struct('plotCurrent', @() []), ...
                'chooseAnalysisBranches', @(files, ~) deal(true(1, numel(files)), false), ...
                'subjectAverageFiles', @() {'a', 'b', 'c'}, 'enterRepoRoot', @() [], ...
                'persistReportNode', @(varargin) [], 'collectEntriesWithField', @(~) nothingToCollect(), ...
                'Workspace', struct('Tree', LinkedTree(), 'GrandAveragesTree', FakeTree(), ...
                'ExportsDirectory', testCase.Folder, 'reportsDirectory', @() fullfile(testCase.Folder, 'Reports'))));
            app.addprop(collector);
            app.(collector) = collect;
        end

        function message = export(testCase, method, app)
        %EXPORT  Run the real METHOD; what its last window said.
            MethodCopy.make(testCase.Folder, '@Alakazam', method, 'exportCopy');
            rehash;
            exportCopy(app);
            message = fileread(fullfile(testCase.Folder, 'message.txt'));
        end

        function standIn(testCase, name, signature, body)
            writelines(["function " + signature, string(body), "end"], fullfile(testCase.Folder, [name '.m']));
            rehash;
        end

        function file = saved(testCase, stem, EEG, call)
            EEG.Call = call;
            file = fullfile(testCase.Folder, [stem '.mat']);
            saveEegCache(file, EEG);
        end
    end
end

% ======================================================================= %
function entries = withFiles(entries)
    for k = 1:numel(entries)
        entries(k).file = sprintf('dataset%d.mat', k);
    end
end

function entries = nothingToCollect()
    entries = []; %#ok<NASGU>
    error('test:x', 'nothing to collect');
end

function entries = qualityEntries()
%QUALITYENTRIES  Two subjects, as collectDataQualityEntries returns them.
    entries = struct('subject', {}, 'group', {}, 'session', {}, 'quality', {}, 'file', {});
    for s = 1:2
        EEG = makeTestEEG('trials', 8, 'nbchan', 2);
        EEG.bindesc = struct('label', {'A', 'B'}, 'index', {1, 2}, 'trials', {1:4, 5:8});
        entries(s) = struct('subject', sprintf('S%02d', s), 'group', '', 'session', '', ...
            'quality', dataQualityMetrics(EEG), 'file', 'x');
    end
end
