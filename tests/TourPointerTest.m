classdef TourPointerTest < matlab.unittest.TestCase
%TOURPOINTERTEST  The tour's "click here" (TourPointer): an animated arrow
%   whose tip lands on the control, from above when there is no room
%   below; a click on it presses the button under it; it goes with its
%   control; it finds a control by its label; and it waits for a dialog to
%   open to point at its OK, as the tour does while a step's dialog waits.
%
%   Run with: runtests('tests/TourPointerTest.m').
%
%   See also TOURPOINTER, ALAKAZAMTOUR.

    properties (Access = private)
        Window      % a dialog-like window for each case
    end

    methods (TestClassSetup)
        function addSourceToPath(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root, 'src', 'Demo')));
        end
    end

    methods (TestMethodSetup)
        function openWindow(testCase)
            try
                testCase.Window = uifigure('Position', [300 300 420 260], 'Name', 'Dialog');
            catch err
                testCase.assumeFail(['A uifigure could not be created here: ' err.message]);
            end
            testCase.addTeardown(@() delete(testCase.Window(isvalid(testCase.Window))));
        end
    end

    methods (Test)
        function theTipLandsOnTheControlsMiddle(testCase)
            button = uibutton(testCase.Window, 'Text', 'OK', 'Position', [200 150 90 30]);
            pointer = TourPointer(button);
            testCase.addTeardown(@() delete(pointer));
            testCase.waitUntilShown(pointer);

            image = pointer.Image;
            testCase.verifyTrue(endsWith(image.ImageSource, 'TourPointer.svg'));
            testCase.verifyEqual(image.Position(1:2) + [8 40], [245 165], 'AbsTol', 1);
        end

        function itFollowsItsControl(testCase)
        %ITFOLLOWSITSCONTROL  A control in a grid gets its place only after
        %   its window has appeared (the Filter dialog's OK reported its
        %   place of making, [100 100 100 22], and was missed); the arrow
        %   shows once the control has stayed put, and moves with it.
            grid = uigridlayout(testCase.Window, [2 3], 'RowHeight', {'1x', 32}, ...
                'ColumnWidth', {'1x', 90, 90});
            ok = uibutton(grid, 'Text', 'OK');
            ok.Layout.Row = 2;
            ok.Layout.Column = 3;
            pointer = TourPointer(ok);
            testCase.addTeardown(@() delete(pointer));
            testCase.waitUntilShown(pointer);
            testCase.verifyEqual(pointer.Image.Position(1:2) + [8 8], testCase.middleOf(ok), 'AbsTol', 1, ...
                'On the OK at the bottom right, not where it was made.');

            before = testCase.middleOf(ok);
            testCase.Window.Position(3:4) = [600 360];   % the window grows: OK moves
            deadline = tic;
            while testCase.middleOf(ok) * [1; 0] == before(1) && toc(deadline) < 5
                pause(0.1);   % the grid places OK anew
            end
            target = testCase.middleOf(ok);
            testCase.assertNotEqual(target(1), before(1), 'OK should have moved.');
            while abs(pointer.Image.Position(1) + 8 - target(1)) > 1 && toc(deadline) < 8
                pause(0.1);
            end
            testCase.verifyEqual(pointer.Image.Position(1:2) + [8 8], target, 'AbsTol', 1, ...
                'It moves with its control.');
        end

        function withNoRoomBelowItComesFromAbove(testCase)
        %WITHNOROOMBELOWITCOMESFROMABOVE  A dialog's OK sits at its bottom
        %   edge, where an arrow hanging below its tip would be cut off.
            button = uibutton(testCase.Window, 'Text', 'OK', 'Position', [320 8 90 30]);
            pointer = TourPointer(button);
            testCase.addTeardown(@() delete(pointer));
            testCase.waitUntilShown(pointer);

            image = pointer.Image;
            testCase.verifyTrue(endsWith(image.ImageSource, 'TourPointerUp.svg'));
            testCase.verifyGreaterThanOrEqual(image.Position(2), 0, 'Inside the window.');
            testCase.verifyEqual(image.Position(1:2) + [8 8], [365 23], 'AbsTol', 1);
        end

        function aClickOnTheArrowPressesTheButton(testCase)
            pressed = 0;
            button = uibutton(testCase.Window, 'Text', 'OK', 'Position', [200 150 90 30], ...
                'ButtonPushedFcn', @(~, ~) press());
            function press()
                pressed = pressed + 1;
            end
            pointer = TourPointer(button);
            image = pointer.Image;

            image.ImageClickedFcn(image, []);

            testCase.verifyEqual(pressed, 1);
            testCase.verifyFalse(isvalid(image), 'The arrow goes once clicked.');
        end

        function itGoesWithItsControl(testCase)
            button = uibutton(testCase.Window, 'Text', 'OK', 'Position', [200 150 90 30]);
            pointer = TourPointer(button);
            image = pointer.Image;

            delete(button);

            testCase.verifyFalse(isvalid(image));
            testCase.verifyFalse(isvalid(pointer));
        end

        function aControlIsFoundByItsLabel(testCase)
            grid = uigridlayout(testCase.Window, [2 2]);
            uibutton(grid, 'Text', 'Cancel');
            ok = uibutton(grid, 'Text', 'OK');
            menu = uidropdown(grid, 'Items', {'Prime, related', 'N400 (n=42-37)'});

            testCase.verifyEqual(TourPointer.find(testCase.Window, 'OK'), ok);
            testCase.verifyEqual(TourPointer.find(testCase.Window, 'N400'), menu, ...
                'A menu is found by an item that starts with the label.');
            testCase.verifyEmpty(TourPointer.find(testCase.Window, 'Compute'));
        end

        function itWaitsForTheDialogToPointAtItsButton(testCase)
        %ITWAITSFORTHEDIALOGTOPOINTATITSBUTTON  The tour starts watching
        %   before the step opens its dialog, which then waits; the arrow
        %   comes once the dialog has been there a moment.
            delete(testCase.Window);
            main = uifigure('Name', 'Main');
            testCase.addTeardown(@() delete(main));
            watcher = TourPointer.watch('OK', main);
            testCase.addTeardown(@() delete(watcher));
            uibutton(main, 'Text', 'OK', 'Position', [20 20 80 30]);   % the main window is left alone

            dialog = uifigure('Position', [300 300 420 260], 'Name', 'Filter');
            testCase.addTeardown(@() delete(dialog));
            uibutton(dialog, 'Text', 'OK', 'Position', [320 8 90 30]);
            deadline = tic;
            while ~watcher.UserData && toc(deadline) < 10
                pause(0.1);
            end
            stop(watcher);

            testCase.verifyTrue(watcher.UserData, 'It should have pointed.');
            testCase.verifyNumElements(findall(dialog, 'Type', 'uiimage'), 1);
            testCase.verifyEmpty(findall(main, 'Type', 'uiimage'), 'Not in an excluded window.');
        end
    end

    methods (Access = private)
        function waitUntilShown(testCase, pointer)
        %WAITUNTILSHOWN  Until the arrow shows: its control has stayed put.
            deadline = tic;
            while ~strcmp(char(pointer.Image.Visible), 'on') && toc(deadline) < 5
                pause(0.1);
            end
            testCase.assertEqual(char(pointer.Image.Visible), 'on', 'The arrow should show.');
        end
    end

    methods (Static, Access = private)
        function xy = middleOf(control)
            p = getpixelposition(control, true);
            xy = [p(1) + p(3) / 2, p(2) + p(4) / 2];
        end
    end
end
