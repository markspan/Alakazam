classdef PlotterTabRaceTest < matlab.unittest.TestCase
%PLOTTERTABRACETEST  A tab deleted while its view was being built
%   (AlakazamPlotter.tabWentAway): building a view draws, and drawing lets a
%   tree selection or a node finished by Apply Template close the tab. The
%   view must then be discarded, not stored on a tab that is gone, which was
%   "Value must be a handle" from setappdata.
%
%   Run with: runtests('tests/PlotterTabRaceTest.m').

    methods (TestClassSetup)
        function addSourceToPath(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root, 'src')));
        end
    end

    methods (Test)
        function aViewForAVanishedTabIsDiscarded(testCase)
            fig = uifigure('Visible', 'off');
            testCase.addTeardown(@() delete(fig));
            tab = uitab(uitabgroup(fig));
            view = uilabel(fig);                 % any handle stands in for the view
            delete(tab);
            testCase.verifyTrue(AlakazamPlotter.tabWentAway(tab, view));
            testCase.verifyFalse(isvalid(view), 'The orphaned view is deleted.');
        end

        function aViewForALiveTabIsKept(testCase)
            fig = uifigure('Visible', 'off');
            testCase.addTeardown(@() delete(fig));
            tab = uitab(uitabgroup(fig));
            view = uilabel(fig);
            testCase.verifyFalse(AlakazamPlotter.tabWentAway(tab, view));
            testCase.verifyTrue(isvalid(view));
        end
    end
end
