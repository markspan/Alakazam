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
%   Where the window sits is pinned on a stand-in for the application (its
%   main window, and a ribbon that takes the outline): it keeps to the main
%   window's right edge as that window widens, unless the user has moved
%   it. The steps themselves need the running application, and are left to
%   trying the tour: see the manual's Getting started.
%
%   Run with: runtests('tests/AlakazamTourTest.m').
%
%   See also ALAKAZAMTOUR, LABELTREE, DEMOTOURSTEST.

    methods (TestClassSetup)
        function addSourceToPath(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            for p = {fullfile(root, 'src'), fullfile(root, 'src', 'Demo'), fullfile(root, 'src', 'Support'), ...
                    fullfile(root, 'tests', 'fixtures')}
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

        function theWindowFollowsTheMainWindowAsItWidens(testCase)
        %THEWINDOWFOLLOWSTHEMAINWINDOWASITWIDENS  startAlakazamTour opens the
        %   tour at once, and the main window widens a moment later, when its
        %   ribbon has measured itself (onRibbonWidthMeasured, which then
        %   calls followMainWindow). The tour goes to the new right edge.
            [tour, main] = testCase.openTour();
            main.Position(3) = main.Position(3) + 400;

            tour.followMainWindow();

            right = main.Position(1) + main.Position(3);
            testCase.verifyEqual(sum(tour.Figure.Position([1 3])), right - 24, 'AbsTol', 2, ...
                'The tour window should end 24 pixels inside the main window''s new right edge.');
        end

        function aWindowTheUserMovedStaysWhereTheyPutIt(testCase)
            [tour, main] = testCase.openTour();
            window = tour.Figure;
            window.Position(1:2) = window.Position(1:2) - [300 100];
            moved = window.Position;
            main.Position(3) = main.Position(3) + 400;

            tour.followMainWindow();

            testCase.verifyEqual(window.Position, moved, 'AbsTol', 2);
        end

        function whatTheWindowSaysAfterACancelDoesTheStep(testCase)
        %WHATTHEWINDOWSAYSAFTERACANCELDOESTHESTEP  Next does the step after
        %   the one shown, so a cancelled step is done again from the step
        %   before it. The window says so when the dialog is cancelled, and
        %   names that step when a later one finds its node missing; doing
        %   what it says, Back to the step it names and Next, does the step.
            tree = LabelTree();
            recording = tree.add('6_N400_preprocessed');
            pressed = {};
            answersOK = false;   % the stand-in's dialogs: Cancel until set
            function press(id)
                pressed{end + 1} = id;
                if answersOK && strcmp(id, 'transform:Filter.m')
                    tree.add('Filter', recording);
                end
            end
            tour = testCase.openTour(threeSteps(), struct('Workspace', FakeApp(struct('Tree', tree)), ...
                'onSelectionChanged', @(~, ~) fprintf(''), 'onRibbonAction', @press));

            tour.next();
            testCase.verifySubstring(tour.Status, 'press Back, then Next', ...
                'A cancelled dialog: the window says how to do the step again.');
            tour.next();
            testCase.verifySubstring(tour.Status, 'the recording > Filter, which is not in the tree');
            advice = regexp(tour.Status, 'go Back to step (\d+) and press Next', 'tokens', 'once');
            testCase.assertNotEmpty(advice, ['The window should name the step to go Back to: ' tour.Status]);

            while tour.Index > str2double(advice{1})
                tour.back();
            end
            answersOK = true;
            tour.next();

            testCase.verifyNotEmpty(AlakazamTour.findNode(tree, {'Filter'}), ...
                'Doing what the window says should have done the Filter step.');
            testCase.verifyEqual(pressed(end), {'transform:Filter.m'});
            testCase.verifyEmpty(tour.Status);
        end

        function aClickWhileAStepRunsDoesNothing(testCase)
        %ACLICKWHILEASTEPRUNSDOESNOTHING  A dialog's wait runs callbacks, so
        %   Next pressed while a step's dialog is open would start the next
        %   step inside this one. The page greys its buttons (test_tour.mjs),
        %   and the tour refuses as well: the click may already be on its way.
            tree = LabelTree();
            recording = tree.add('6_N400_preprocessed');
            tour = [];
            during = [];
            function press(~)
                during = tour.Index;
                tour.next();
                during(2) = tour.Index;
                tour.back();
                during(3) = tour.Index;
                tree.add('Filter', recording);   % then the user presses OK
            end
            tour = testCase.openTour(threeSteps(), struct('Workspace', FakeApp(struct('Tree', tree)), ...
                'onSelectionChanged', @(~, ~) fprintf(''), 'onRibbonAction', @press));

            tour.next();

            testCase.verifyEqual(during, [2 2 2], ...
                'Next and Back pressed while the step''s dialog was open should do nothing.');
            testCase.verifyEqual(tour.Index, 2);
            testCase.verifyEmpty(tour.Status, 'The step itself was done.');
        end

        function aStepDoneByHandIsShownNotDoneAgain(testCase)
            tree = LabelTree();
            recording = tree.add('6_N400_preprocessed');
            byHand = tree.add('Filter', recording);
            pressed = {};
            selected = {};
            tour = testCase.openTour(threeSteps(), struct('Workspace', FakeApp(struct('Tree', tree)), ...
                'onSelectionChanged', @(node, ~) noteSelection(node), ...
                'onRibbonAction', @(id) notePress(id)));
            function noteSelection(node)
                selected{end + 1} = node.Id;
            end
            function notePress(id)
                pressed{end + 1} = id;
            end

            tour.next();

            testCase.verifyEmpty(pressed, 'The step was done by hand: Filter is not pressed again.');
            testCase.verifyEqual(selected(end), {byHand}, 'The Filter node made by hand is shown.');
            testCase.verifySubstring(tour.Status, 'done this step already');
        end

        function aMessageLeftOpenGetsTheArrowOnItsOK(testCase)
        %AMESSAGELEFTOPENGETSTHEARROWONITSOK  List events, DefineBins and
        %   Apply to All end on a message (infoDialog), which stays open
        %   when the step is over; the arrow shows how to close it.
            tree = LabelTree();
            recording = tree.add('6_N400_preprocessed');
            message = [];
            function press(~)
                tree.add('Filter', recording);
                message = infoDialog('Filtered.', 'A message');
            end
            function closeMessage()
                if ~isempty(message) && isvalid(message)
                    delete(message);
                end
            end
            tour = testCase.openTour(threeSteps(), struct('Workspace', FakeApp(struct('Tree', tree)), ...
                'onSelectionChanged', @(~, ~) fprintf(''), 'onRibbonAction', @press));
            testCase.addTeardown(@closeMessage);

            tour.next();

            testCase.assertNotEmpty(message);
            testCase.verifyNumElements(findall(message, 'Type', 'uiimage'), 1, ...
                'The message''s OK should have the arrow.');
            delete(message);   % closed: the arrow goes with it, quietly
            testCase.verifyEmpty(tour.Status);
        end

        function onlyAnHttpsLinkIsOpened(testCase)
        %ONLYANHTTPSLINKISOPENED  The page makes links of https addresses
        %   only, and the window opens nothing else a page might send.
            opened = {};
            function note(url)
                opened{end + 1} = url;
            end
            browse = @note;
            chapter = 'https://socialsci.libretexts.org/Bookshelves/X_%28Luck%29/02%3A_One';
            testCase.verifyTrue(AlakazamTour.openLink(chapter, browse));
            for refused = {'http://example.com', 'javascript:alert(1)', 'file:///C:/x', ...
                    'https://example.com/a b', ''}
                testCase.verifyFalse(AlakazamTour.openLink(refused{1}, browse), refused{1});
            end
            testCase.verifyEqual(opened, {chapter});
        end

        function aStepPointsAtItsControlUntilTheStepChanges(testCase)
        %ASTEPPOINTSATITSCONTROLUNTILTHESTEPCHANGES  A step that leaves the
        %   user a control to click in the main window (demoTours' point, as
        %   the scalp map's Bin menu) gets the animated arrow on it, in the
        %   plot on show; going on, or back, takes it away.
            tree = LabelTree();
            recording = tree.add('6_N400_preprocessed');
            steps = [tourStep('Welcome', []), ...
                     tourStep('The scalp', runStep({}, 'ScalpDistribution.m'), 'N400')];
            [tour, main, app] = testCase.openTour(steps, struct('Workspace', FakeApp(struct('Tree', tree)), ...
                'onSelectionChanged', @(~, ~) fprintf(''), 'PlotsTabGroup', [], ...
                'onRibbonAction', @(~) tree.add('ScalpDistribution', recording)));
            group = uitabgroup(main, 'Position', [10 10 700 500]);
            uitab(group, 'Title', 'An average');   % another tab, not on show
            shown = uitab(group, 'Title', 'ScalpDistribution');
            group.SelectedTab = shown;
            menu = uidropdown(shown, 'Items', {'Prime, related', 'N400 (n=42-37)'}, ...
                'Position', [40 300 220 22]);
            app.PlotsTabGroup = group;

            tour.next();

            arrows = findall(main, 'Type', 'uiimage');
            testCase.assertNumElements(arrows, 1, 'The Bin menu should be pointed at.');
            p = getpixelposition(menu, true);
            tip = arrows.Position(1:2) + [8 40];
            testCase.verifyEqual(tip, [p(1) + p(3) / 2, p(2) + p(4) / 2], 'AbsTol', 1, ...
                'The arrow''s tip should be on the menu.');
            tour.back();
            testCase.verifyEmpty(findall(main, 'Type', 'uiimage'), 'Another step: the arrow goes.');
        end
    end

    methods (Test)
        function aChoiceDecidesTheStepsThatFollowIt(testCase)
        %ACHOICEDECIDESTHESTEPSTHATFOLLOWIT  The first option is picked until
        %   another is; then the steps for it are in, those for the first out,
        %   the paths after it filled in from it, and the window stays where
        %   it is. The page is told the choice and the pick. A value the
        %   choice does not offer goes back to the first.
            tree = LabelTree();
            tree.add('6_N400_preprocessed');
            tour = testCase.openTour(choiceSteps(), struct('Workspace', FakeApp(struct('Tree', tree)), ...
                'onSelectionChanged', @(~, ~) fprintf(''), 'onRibbonAction', @(~) fprintf('')));
            tour.next();   % to the choice
            testCase.verifyEqual(tour.Picks.filter, 'fir');
            testCase.verifyEqual({tour.Tour.steps.title}, {'Welcome', 'Which filter?', 'Filter', 'Epochs'});
            testCase.verifyEqual(tour.Tour.steps(4).does.node, {'Filter'});
            testCase.verifyEqual(pageData(tour).choice.picked, 'fir');

            tour.choose('filter', 'butterworth');

            testCase.verifyEqual(tour.Index, 2, 'The window stays at the choice.');
            testCase.verifyEqual({tour.Tour.steps.title}, ...
                {'Welcome', 'Which filter?', 'Install', 'Butterworth', 'Epochs'});
            testCase.verifyEqual(tour.Tour.steps(5).does.node, {'ButterworthFilter'});
            testCase.verifyEqual(tour.Tour.steps(4).text, 'Filter with ButterworthFilter.');
            data = pageData(tour);
            testCase.verifyEqual(data.choice.picked, 'butterworth');
            testCase.verifyEqual(data.count, 5);

            tour.choose('filter', 'chebyshev');
            testCase.verifyEqual(tour.Picks.filter, 'fir', 'Not an option: the first again.');
        end

        function everyWayThroughIsResolved(testCase)
            [tours, picks] = AlakazamTour.variants(struct('title', 'T', 'steps', choiceSteps()));
            testCase.verifyEqual(cellfun(@(p) p.filter, picks, 'UniformOutput', false), {'fir', 'butterworth'});
            testCase.verifyEqual(cellfun(@(t) numel(t.steps), tours), [4 5]);
            [tours, picks] = AlakazamTour.variants(struct('title', 'T', 'steps', threeSteps()));
            testCase.verifyNumElements(tours, 1, 'A tour without a choice has one way through.');
            testCase.verifyEmpty(fieldnames(picks{1}));
        end

        function installingAPluginOpensTheListOnIt(testCase)
        %INSTALLINGAPLUGINOPENSTHELISTONIT  Next opens Install plugins on the
        %   plugin, which waits for the user, not for the step: the arrow is
        %   put on its Install once it is open, and the step is not taken for
        %   one that made nothing.
            asked = {};
            list = [];
            function manage(repo)
                asked{end + 1} = repo;
                list = uifigure('Name', 'Install plugins', 'Tag', 'PluginsDialog');
                uibutton(list, 'Text', 'Install', 'Position', [40 40 90 22]);
            end
            function closeList()
                if ~isempty(list) && isvalid(list)
                    delete(list);
                end
            end
            steps = [tourStep('Welcome', []), ...
                     tourStep('Install', installPlugin('AlakazamNoSuchPlugin', 'NoSuchPluginStep.m'), 'Install')];
            tour = testCase.openTour(steps, struct('Workspace', FakeApp(struct('Tree', LabelTree())), ...
                'onSelectionChanged', @(~, ~) fprintf(''), 'onManagePlugins', @manage));
            testCase.addTeardown(@closeList);

            tour.next();

            testCase.verifyEqual(asked, {'AlakazamNoSuchPlugin'});
            testCase.verifyNumElements(findall(list, 'Type', 'uiimage'), 1, ...
                'The list''s Install should have the arrow.');
            testCase.verifyEmpty(tour.Status, 'The list waits for the user: nothing is missing yet.');
        end

        function aPluginInstalledAlreadyIsShownAsDone(testCase)
        %APLUGININSTALLEDALREADYISSHOWNASDONE  Its transformation is on the
        %   path (here a function that is, demoTours): the list is shown, and
        %   the window says the step was done already.
            asked = {};
            steps = [tourStep('Welcome', []), ...
                     tourStep('Install', installPlugin('AlakazamDemo', 'demoTours.m'), 'Install')];
            tour = testCase.openTour(steps, struct('Workspace', FakeApp(struct('Tree', LabelTree())), ...
                'onSelectionChanged', @(~, ~) fprintf(''), ...
                'onManagePlugins', @(repo) noteRepo(repo)));
            function noteRepo(repo)
                asked{end + 1} = repo;
            end

            tour.next();

            testCase.verifyEqual(asked, {'AlakazamDemo'});
            testCase.verifySubstring(tour.Status, 'done this step already');
        end

        function aPluginsStepBeforeItIsInstalledSaysHowToInstallIt(testCase)
        %APLUGINSSTEPBEFOREITISINSTALLEDSAYSHOWTOINSTALLIT  Its button is not
        %   on the ribbon, so nothing is pressed, and the window names the
        %   step to go Back to.
            pressed = {};
            tree = LabelTree();
            tree.add('6_N400_preprocessed');
            steps = [tourStep('Welcome', []), ...
                     tourStep('Install', installPlugin('AlakazamNoSuchPlugin', 'NoSuchPluginStep.m')), ...
                     tourStep('Use it', runStep({}, 'NoSuchPluginStep.m'))];
            tour = testCase.openTour(steps, struct('Workspace', FakeApp(struct('Tree', tree)), ...
                'onSelectionChanged', @(~, ~) fprintf(''), 'onManagePlugins', @(~) fprintf(''), ...
                'onRibbonAction', @(id) notePress(id)));
            function notePress(id)
                pressed{end + 1} = id;
            end

            tour.next();   % the list, closed without installing
            tour.next();

            testCase.verifyEmpty(pressed);
            testCase.verifySubstring(tour.Status, 'NoSuchPluginStep is a plugin, and it is not installed yet');
            testCase.verifySubstring(tour.Status, 'go Back to step 1 and press Next');
        end
    end

    methods (Access = private)
        function [tour, main, app] = openTour(testCase, steps, members)
        %OPENTOUR  A tour of STEPS (a single step that does nothing when not
        %   given), on a stand-in for the application with MEMBERS: a main
        %   window of the size the real one opens at, and a ribbon that takes
        %   the outline.
            if nargin < 2
                steps = tourStep('One', []);
            end
            if nargin < 3
                members = struct();
            end
            try
                main = uifigure('Position', [100 100 1280 720]);
            catch err
                testCase.assumeFail(['A uifigure could not be created here: ' err.message]);
            end
            testCase.addTeardown(@() delete(main));
            members.MainFigure = main;
            members.Ribbon = FakeApp(struct('highlight', @(~) fprintf(''), ...
                'demoClick', @() fprintf('')));
            app = FakeApp(members);
            tour = AlakazamTour(app, struct('title', 'Test', 'steps', steps));
            testCase.addTeardown(@() delete(tour));
        end
    end
end

% ======================================================================= %
function steps = threeSteps()
%THREESTEPS  A welcome, then Filter on the recording, then DefineBins on
%   that: the start of the chapter 2 tour, as demoTours writes it.
    steps = [tourStep('Welcome', []), ...
             tourStep('High-pass filter', runStep({}, 'Filter.m')), ...
             tourStep('Epochs', runStep({'Filter'}, 'DefineBins.m'))];
end

function s = tourStep(title, does, point)
%TOURSTEP  A step as demoTours' step makes it; POINT the control to point at.
    if nargin < 3
        point = '';
    end
    s = struct('title', title, 'text', 'What the step is about.', 'highlight', '', ...
        'does', {does}, 'point', point, 'choice', [], 'when', '');
end

function d = runStep(path, entry)
%RUNSTEP  What demoTours' runStep makes, without a template.
    d = struct('kind', 'transform', 'node', {path}, 'entry', entry, 'template', '', ...
        'templateNode', 0, 'button', '', 'channel', '', 'plugin', '');
end

function d = installPlugin(repo, entry)
%INSTALLPLUGIN  What demoTours' installPlugin makes.
    d = struct('kind', 'installPlugin', 'node', {[]}, 'entry', entry, 'template', '', ...
        'templateNode', 0, 'button', '', 'channel', '', 'plugin', repo);
end

function steps = choiceSteps()
%CHOICESTEPS  A welcome, the choice of filter as demoTours makes it, the
%   steps for each option, and one after both that works on the filter's
%   node, {filter}.
    filters = struct('name', 'filter', 'options', struct('value', {'fir', 'butterworth'}, ...
        'label', {'Filter', 'Butterworth'}, ...
        'tokens', {struct('filter', 'Filter'), struct('filter', 'ButterworthFilter')}));
    steps = [tourStep('Welcome', []), ...
             tourStep('Which filter?', []), ...
             tourStep('Filter', runStep({}, 'Filter.m')), ...
             tourStep('Install', installPlugin('AlakazamButterworth', 'ButterworthFilter.m')), ...
             tourStep('Butterworth', runStep({}, 'ButterworthFilter.m')), ...
             tourStep('Epochs', runStep({'{filter}'}, 'DefineBins.m'))];
    steps(2).choice = filters;
    [steps(3).when] = deal('filter=fir');
    [steps(4:5).when] = deal('filter=butterworth');
    steps(5).text = 'Filter with {filter}.';
end

function data = pageData(tour)
%PAGEDATA  What the tour window's page was last sent.
    page = findall(tour.Figure, 'Type', 'uihtml');
    data = page(1).Data;
end
