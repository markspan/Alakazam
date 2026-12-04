classdef RibbonHighlightTest < matlab.unittest.TestCase
%RIBBONHIGHLIGHTTEST  AlakazamRibbon.highlight, which the guided tour uses to
%   point at a button: it finds the button on whichever tab holds it, and
%   refuses one that is not there rather than outlining nothing.
%
%   The page's half, the outline itself, is tested with jsdom in
%   src/webtree/test_ribbon.mjs (npm test).
%
%   Run with: runtests('tests/RibbonHighlightTest.m').
%
%   See also ALAKAZAMRIBBON, ALAKAZAMTOUR.

    properties (Access = private)
        Ribbon
    end

    methods (TestClassSetup)
        function addSourceToPath(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root, 'src')));
        end
    end

    methods (TestMethodSetup)
        function build(testCase)
        %BUILD  The real ribbon, over the real transformations, hidden.
            try
                fig = uifigure('Visible', 'off');
            catch ME
                testCase.assumeFail(['A uifigure could not be created here: ' ME.message]);
            end
            testCase.addTeardown(@() delete(fig));
            root = fileparts(fileparts(mfilename('fullpath')));
            % A cell of roots, as Plugins.roots gives the app: the first is
            % the built-in one.
            testCase.Ribbon = AlakazamRibbon(fig, {fullfile(root, 'src', 'Transformations')});
        end
    end

    methods (Test)
        function aButtonOnAnyTabIsFound(testCase)
            testCase.verifyTrue(testCase.Ribbon.highlight('tour'), 'The Alakazam tab.');
            testCase.verifyTrue(testCase.Ribbon.highlight('transform:Filter.m'), 'The Tools tab.');
            testCase.verifyTrue(testCase.Ribbon.highlight('defineGrandAverage'), 'The Grand Average tab.');
            testCase.verifyTrue(testCase.Ribbon.highlight('exportMeasurements'), 'The Export/Report tab.');
        end

        function aButtonThatIsNotThereIsRefused(testCase)
            testCase.verifyFalse(testCase.Ribbon.highlight('transform:NoSuchStep.m'));
        end

        function anEmptyIdTakesTheOutlineAway(testCase)
            testCase.verifyTrue(testCase.Ribbon.highlight(''));
        end
    end
end
