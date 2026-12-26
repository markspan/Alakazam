classdef SyncActiveDatasetTest < matlab.unittest.TestCase
%SYNCACTIVEDATASETTEST  A ribbon step runs on the dataset whose tab the user
%   turned to.
%
%   The real method (MethodCopy) on a fake app, with real cache files.
%
%   Run with: runtests('tests/SyncActiveDatasetTest.m').
%
%   See also FAKEAPP, FAKETREE, METHODCOPY.

    properties
        Folder
    end

    methods (TestMethodSetup)
        function copyTheMethods(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.Folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            for p = {fullfile(root, 'src'), fullfile(root, 'src', 'Support'), fullfile(root, 'tests', 'fixtures'), testCase.Folder}
                testCase.applyFixture(matlab.unittest.fixtures.PathFixture(p{1}));
            end
            testCase.applyFixture(matlab.unittest.fixtures.SuppressedWarningsFixture('MATLAB:dispatcher:nameConflict'));
            MethodCopy.make(testCase.Folder, '@Alakazam', 'syncActiveDataset', 'syncCopy');
            MethodCopy.make(testCase.Folder, '@Alakazam', 'loadNodeEEG', 'loadCopy');
            % The message box writes in the fake app's window, a map.
            writelines(["function uialert(window, text, varargin)", "window('message') = text;", "end"], ...
                fullfile(testCase.Folder, 'uialert.m'));
            rehash;
        end
    end

    methods (Test)
        function theDatasetsRealPlaceWinsOverThePathStoredInIt(testCase)
        %   As in a workspace that was copied from another computer.
            [app, files] = testCase.twoDatasets();

            syncCopy(app, files{2});

            testCase.verifyEqual(app.Workspace.EEG.id, 'second');
            testCase.verifyEqual(app.Workspace.EEG.File, files{2});
            testCase.verifyEqual(app.Workspace.Tree.SelectedNodes.UserData, files{2});
        end

        function aMissingFileIsReportedAndTheActiveDatasetStays(testCase)
            [app, files] = testCase.twoDatasets();
            syncCopy(app, files{1});
            delete(files{2});

            syncCopy(app, files{2});

            testCase.assertTrue(isKey(app.MainFigure, 'message'), 'Nothing was said about the missing file.');
            testCase.verifySubstring(app.MainFigure('message'), 'switch to this dataset');
            testCase.verifyEqual(app.Workspace.EEG.id, 'first');
            testCase.verifyEqual(app.Workspace.Tree.SelectedNodes.UserData, files{1});
        end
    end

    methods (Access = private)
        function [app, files] = twoDatasets(testCase)
        %TWODATASETS  Two cache files that name a place on another computer as
        %   their own, and an app with a node for each.
            names = {'first', 'second'};
            files = fullfile(testCase.Folder, strcat(names, '.mat'));
            for k = 1:2
                EEG = struct('id', names{k}, 'File', ['X:\elsewhere\' names{k} '.mat']);
                save(files{k}, 'EEG');
            end
            app = FakeApp(struct('MainFigure', containers.Map(), 'deselectOtherTrees', @(~) [], ...
                'Workspace', struct('EEG', [], 'ActiveTree', [], 'Tree', FakeTree(files), ...
                'GrandAveragesTree', FakeTree(), 'ReportsTree', FakeTree())));
            app.addprop('loadNodeEEG');
            app.loadNodeEEG = @(file, action) loadCopy(app, file, action);
        end
    end
end
