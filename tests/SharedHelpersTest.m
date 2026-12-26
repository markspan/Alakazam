classdef SharedHelpersTest < matlab.unittest.TestCase
%SHAREDHELPERSTEST  The small functions in TransTools that several steps and
%   reports share: channel names, the window or the whole epoch, and the name
%   of a subject in a message.
%
%   Run with:  results = runtests('SharedHelpersTest');

    methods (TestClassSetup)
        function addTransformations(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root, 'src', 'Transformations')));
        end
    end

    methods (Test)
        function aChannelWithoutANameIsCalledAfterItsRow(testCase)
            EEG = struct('data', zeros(3, 5), 'chanlocs', struct('labels', {'Cz', '', ' Pz '}));
            testCase.verifyEqual(TransTools.ChannelLabels(EEG), {'Cz', 'Ch2', 'Pz'});
            testCase.verifyEqual(TransTools.ChannelLabels(EEG, 2), {'Cz', 'Ch2'});
            testCase.verifyEqual(TransTools.ChannelLabels(EEG, 4), {'Cz', 'Ch2', 'Pz', 'Ch4'});
            testCase.verifyEqual(TransTools.ChannelLabels(struct('data', zeros(2, 5))), {'Ch1', 'Ch2'});
        end

        function anUnsetWindowIsTheWholeEpoch(testCase)
            EEG = struct('data', zeros(1, 11), 'times', -50:10:50);
            [lo, hi] = TransTools.WindowOrEpoch(EEG, 0, 0, 'Alakazam:Test');
            testCase.verifyEqual([lo hi], [1 11]);
            [lo, hi] = TransTools.WindowOrEpoch(EEG, -10, 20, 'Alakazam:Test');
            testCase.verifyEqual([lo hi], [5 8]);
            testCase.verifyError(@() TransTools.WindowOrEpoch(EEG, 200, 300, 'Alakazam:Test'), 'Alakazam:Test');
        end

        function aSubjectIsNamedByItsRecording(testCase)
            file = fullfile('cache', 'Average25225213.mat');
            name = @(varargin) TransTools.SubjectName(file, varargin{:});
            testCase.verifyEqual(name(struct('setname', '12_N400')), '12_N400 / Average25225213');
            testCase.verifyEqual(name(struct('setname', ' ', 'filename', '12.set')), '12 / Average25225213');
            testCase.verifyEqual(name(struct('setname', [])), 'Average25225213');
            testCase.verifyEqual(name(), 'Average25225213');
        end
    end
end
