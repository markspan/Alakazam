classdef PrepareDemoWorkspaceTest < matlab.unittest.TestCase
%PREPAREDEMOWORKSPACETEST  The workspace a guided tour runs in
%   (prepareDemoWorkspace): made of copies, in a folder of its own, afresh
%   each time, and the example data downloaded only when it is missing and
%   the user agrees.
%
%   The data folder here is a temporary one with stand-in recordings, and
%   the question and the download are stand-ins that record whether they
%   were used, so nothing is downloaded and no dialog opens.
%
%   Run with: runtests('tests/PrepareDemoWorkspaceTest.m').
%
%   See also PREPAREDEMOWORKSPACE, DEMOTOURS, DEMOTOURSTEST.

    properties (Access = private)
        DataRoot    % a stand-in for Data/Luck
        Folder      % where the tour's workspace is made
        Tours       % demoTours()
        Asked = 0       % how often the download question was asked
        Downloaded = 0  % how often the download ran
    end

    methods (TestClassSetup)
        function addSourceToPath(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root, 'src', 'Demo')));
            testCase.Tours = demoTours();
        end
    end

    methods (TestMethodSetup)
        function makeFolders(testCase)
            scratch = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture()).Folder;
            testCase.DataRoot = fullfile(scratch, 'Luck');
            testCase.Folder = fullfile(scratch, 'tour');
            testCase.Asked = 0;
            testCase.Downloaded = 0;
        end
    end

    methods (Test)
        function theWorkspaceIsMadeOfCopies(testCase)
            original = testCase.addRecording('ch2', '6_N400_preprocessed', true);

            wksp = testCase.prepare(testCase.Tours(1), 'Agree', false);

            spec = jsondecode(fileread(wksp));
            slash = @(p) [strrep(p, '\', '/') '/'];
            testCase.verifyEqual(spec.RawDirectory, slash(fullfile(testCase.Folder, 'raw')));
            testCase.verifyEqual(spec.CacheDirectory, slash(fullfile(testCase.Folder, 'cache')));
            testCase.verifyEqual(spec.ExportsDirectory, slash(fullfile(testCase.Folder, 'exports')));
            raw = dir(fullfile(testCase.Folder, 'raw'));
            testCase.verifyEqual(sort({raw(~[raw.isdir]).name}), ...
                {'6_N400_preprocessed.fdt', '6_N400_preprocessed.set'}, 'With its data file.');
            testCase.verifyTrue(isfile(original), 'The original stays where it was.');
            testCase.verifyEqual([testCase.Asked, testCase.Downloaded], [0, 0], ...
                'Nothing is asked or downloaded when the data is there.');
        end

        function aDeclinedDownloadStartsNothing(testCase)
            wksp = testCase.prepare(testCase.Tours(1), 'Agree', false);

            testCase.verifyEqual(wksp, '');
            testCase.verifyEqual([testCase.Asked, testCase.Downloaded], [1, 0]);
            testCase.verifyFalse(isfolder(testCase.Folder), 'No workspace is made.');
        end

        function anAgreedDownloadIsUsed(testCase)
            wksp = testCase.prepare(testCase.Tours(1), 'Agree', true, ...
                'Download', @() testCase.addRecording('ch2', '6_N400_preprocessed', false));

            testCase.verifyEqual([testCase.Asked, testCase.Downloaded], [1, 1]);
            testCase.verifyTrue(isfile(fullfile(testCase.Folder, 'raw', '6_N400_preprocessed.set')));
            testCase.verifyTrue(isfile(wksp));
        end

        function aDownloadThatBringsTooLittleIsSaid(testCase)
            testCase.verifyError(@() testCase.prepare(testCase.Tours(1), 'Agree', true), ...
                'Alakazam:prepareDemoWorkspace');
        end

        function theStudyNeedsEveryRecording(testCase)
        %THESTUDYNEEDSEVERYRECORDING  Nine of the ten are not the data: the
        %   download is offered, rather than a study of nine.
            for k = 1:9
                testCase.addRecording('ch3', sprintf('%d_N400_preprocessed', k), false);
            end

            wksp = testCase.prepare(testCase.Tours(2), 'Agree', false);

            testCase.verifyEqual(wksp, '');
            testCase.verifyEqual(testCase.Asked, 1);
        end

        function eachStartBeginsAfresh(testCase)
            testCase.addRecording('ch2', '6_N400_preprocessed', false);
            testCase.prepare(testCase.Tours(1), 'Agree', false);
            stray = fullfile(testCase.Folder, 'cache', 'Filter.mat');
            fclose(fopen(stray, 'w'));   % a node from the last time

            testCase.prepare(testCase.Tours(1), 'Agree', false);

            testCase.verifyFalse(isfile(stray), 'A tour that found its steps done would show nothing.');
        end
    end

    methods (Access = private)
        function wksp = prepare(testCase, tour, varargin)
        %PREPARE  prepareDemoWorkspace on the stand-in data, answering the
        %   download question with AGREE and counting what was used.
            parsed = inputParser();
            parsed.addParameter('Agree', false);
            parsed.addParameter('Download', @() []);
            parsed.parse(varargin{:});
            download = parsed.Results.Download;
            agree = parsed.Results.Agree;
            wksp = prepareDemoWorkspace(tour, '', 'Folder', testCase.Folder, ...
                'DataRoot', testCase.DataRoot, ...
                'Ask', @(~) testCase.answer(agree), ...
                'Download', @() testCase.download(download));
        end

        function ok = answer(testCase, agree)
            testCase.Asked = testCase.Asked + 1;
            ok = agree;
        end

        function download(testCase, fcn)
            testCase.Downloaded = testCase.Downloaded + 1;
            fcn();
        end

        function file = addRecording(testCase, chapter, stem, withData)
        %ADDRECORDING  A stand-in .set under the data folder's CHAPTER, with
        %   an .fdt beside it when WITHDATA.
            folder = fullfile(testCase.DataRoot, chapter);
            if ~isfolder(folder)
                mkdir(folder);
            end
            file = fullfile(folder, [stem '.set']);
            fclose(fopen(file, 'w'));
            if withData
                fclose(fopen(fullfile(folder, [stem '.fdt']), 'w'));
            end
        end
    end
end
