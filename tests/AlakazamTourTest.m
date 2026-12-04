classdef AlakazamTourTest < matlab.unittest.TestCase
%ALAKAZAMTOURTEST  How the guided tour finds the node a step works on
%   (AlakazamTour.findNode), which is what lets Next follow a user who did
%   the steps before it by hand, and tell a step already done (findNode on
%   its result, onEveryRecording after Apply to All) from one to do.
%
%   A step names its node by the labels below the tour's recording, as the
%   tree shows them. The cases pin which recording that is (the first as a
%   person counts, so subject 1 of ten), that the same labels under another
%   recording are not it, that a step done twice gives the newest (by the
%   number in its id, since the tree lists n10 before n2), and that a step
%   not done yet gives nothing, which the window then says.
%
%   The window itself needs the running application, and is left to trying
%   the tour: see the manual's Getting started.
%
%   Run with: runtests('tests/AlakazamTourTest.m').
%
%   See also ALAKAZAMTOUR, LABELTREE, DEMOTOURSTEST.

    methods (TestClassSetup)
        function addSourceToPath(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            for p = {fullfile(root, 'src', 'Demo'), fullfile(root, 'tests', 'fixtures')}
                testCase.applyFixture(matlab.unittest.fixtures.PathFixture(p{1}));
            end
        end
    end

    methods (Test)
        function theRecordingItselfIsTheEmptyPath(testCase)
            tree = LabelTree();
            recording = tree.add('6_N400_preprocessed');
            tree.add('Filter', recording);

            node = AlakazamTour.findNode(tree, {});

            testCase.verifyEqual(node.Id, recording);
        end

        function aPathBelowTheRecordingIsFound(testCase)
            tree = LabelTree();
            bins = tree.addPath({'6_N400_preprocessed', 'Filter', 'DefineBins'});
            tree.addPath({'7_N400_preprocessed', 'Filter', 'DefineBins', 'Baseline'});

            node = AlakazamTour.findNode(tree, {'Filter', 'DefineBins'});

            testCase.verifyEqual(node.Id, bins);
        end

        function theFirstRecordingIsTheFirstAsAPersonCounts(testCase)
        %THEFIRSTRECORDINGISTHEFIRSTASAPERSONCOUNTS  Subject 2 before 10,
        %   where text order puts 10 first.
            tree = LabelTree();
            tree.addPath({'10_N400_preprocessed', 'Filter'});
            second = tree.addPath({'2_N400_preprocessed', 'Filter'});

            node = AlakazamTour.findNode(tree, {'Filter'});

            testCase.verifyEqual(node.Id, second);
        end

        function theSameLabelsUnderAnotherRecordingAreNotIt(testCase)
            tree = LabelTree();
            tree.add('1_N400_preprocessed');
            tree.addPath({'2_N400_preprocessed', 'Filter'});

            testCase.verifyEmpty(AlakazamTour.findNode(tree, {'Filter'}), ...
                'Only the first recording''s nodes are the tour''s.');
        end

        function aStepDoneTwiceGivesTheNewest(testCase)
        %ASTEPDONETWICEGIVESTHENEWEST  The second Filter is n10, which the
        %   tree lists before n2.
            tree = LabelTree();
            recording = tree.add('1_N400_preprocessed');
            tree.add('Filter', recording);                       % n2
            for k = 3:9
                tree.add(sprintf('Other%d', k), recording);      % n3 to n9
            end
            again = tree.add('Filter', recording);               % n10

            node = AlakazamTour.findNode(tree, {'Filter'});

            testCase.verifyEqual(again, 'n10');
            testCase.verifyEqual(node.Id, again);
        end

        function aStepNotDoneYetGivesNothing(testCase)
            tree = LabelTree();
            tree.addPath({'1_N400_preprocessed', 'Filter'});

            testCase.verifyEmpty(AlakazamTour.findNode(tree, {'Filter', 'DefineBins'}));
            testCase.verifyEmpty(AlakazamTour.findNode(LabelTree(), {}), 'An empty tree.');
        end

        function applyToAllIsDoneWhenEveryRecordingHasThePath(testCase)
            tree = LabelTree();
            tree.addPath({'1_N400_preprocessed', 'Filter', 'DefineBins'});
            second = tree.add('2_N400_preprocessed');

            testCase.verifyFalse(AlakazamTour.onEveryRecording(tree, {'Filter'}), ...
                'The second recording has no Filter yet.');
            tree.add('Filter', second);
            testCase.verifyTrue(AlakazamTour.onEveryRecording(tree, {'Filter'}));
            testCase.verifyFalse(AlakazamTour.onEveryRecording(LabelTree(), {'Filter'}), ...
                'An empty tree has nothing done.');
        end

        function aNameWithoutANumberComesAfterThoseWithOne(testCase)
            order = AlakazamTour.naturalOrder({'pilot', '10_a', '2_a', '1_b', '1_a'});
            names = {'pilot', '10_a', '2_a', '1_b', '1_a'};
            testCase.verifyEqual(names(order), {'1_a', '1_b', '2_a', '10_a', 'pilot'});
        end

        function aPathIsDescribedAsTheTreeShowsIt(testCase)
            testCase.verifyEqual(AlakazamTour.describePath({'Filter', 'DefineBins'}), ...
                'the recording > Filter > DefineBins');
            testCase.verifyEqual(AlakazamTour.describePath({}), 'the recording');
        end
    end
end
