classdef DemoToursTest < matlab.unittest.TestCase
%DEMOTOURSTEST  The guided tours (demoTours) still describe the application
%   they tour: every button a step outlines or presses exists, every step it
%   runs is a transformation, every setting it opens a dialog with is the
%   template's for that step, and every node a step works on is made by the
%   steps before it.
%
%   A tour is text and data about other code, which changes without the
%   tour noticing: a renamed button would leave a step outlining nothing,
%   a reordered template would open a dialog with another step's settings,
%   a step taken out would leave the next one saying its node is missing. These cases catch each of those without running the app.
%
%   Run with: runtests('tests/DemoToursTest.m').
%
%   See also DEMOTOURS, ALAKAZAMTOUR, ALAKAZAMTOURTEST.

    properties (Constant, Access = private)
        MaxTextChars = 700    % what the tour window shows without scrolling, marks not counted
        MaxTitleChars = 32    % one line at the window's width
    end

    properties (Access = private)
        Root    % the repository root
        Tours   % demoTours()
    end

    methods (TestClassSetup)
        function addSourceToPath(testCase)
            testCase.Root = fileparts(fileparts(mfilename('fullpath')));
            for p = {fullfile(testCase.Root, 'src', 'Demo'), fullfile(testCase.Root, 'src', 'Support')}
                testCase.applyFixture(matlab.unittest.fixtures.PathFixture(p{1}));
            end
            testCase.Tours = demoTours();
        end
    end

    methods (Test)
        function thereAreTheTwoToursTheButtonOffers(testCase)
            testCase.verifyEqual({testCase.Tours.id}, {'chapter2', 'chapter3'});
            for tour = testCase.Tours
                testCase.verifyNotEmpty(tour.steps, tour.id);
                testCase.verifyNotEmpty(tour.summary, tour.id);
            end
        end

        function everyStepFitsTheWindow(testCase)
            for tour = testCase.Tours
                for k = 1:numel(tour.steps)
                    s = tour.steps(k);
                    where = sprintf('%s step %d', tour.id, k);
                    testCase.verifyNotEmpty(s.title, where);
                    testCase.verifyLessThanOrEqual(numel(s.title), testCase.MaxTitleChars, where);
                    testCase.verifyNotEmpty(s.text, where);
                    shown = regexprep(s.text, '\[([^\]]+)\]\([^)]*\)', '$1');   % a link shows its text
                    shown = erase(shown, {'**', '*', '`'});                     % what the reader sees
                    testCase.verifyLessThanOrEqual(numel(shown), testCase.MaxTextChars, where);
                end
            end
        end

        function eachWelcomeLinksToItsChapter(testCase)
        %EACHWELCOMELINKSTOITSCHAPTER  The welcome step links to the chapter
        %   the tour reads alongside, on LibreTexts, as a link the tour's
        %   page makes (https, and no ( ) or space in the address, which
        %   would end it early: see demoTours, TEXT STYLE).
            for tour = testCase.Tours
                url = tour.chapterUrl;
                testCase.verifyTrue(startsWith(url, ...
                    'https://socialsci.libretexts.org/Bookshelves/Psychology/Biological_Psychology/'), tour.id);
                testCase.verifyFalse(contains(url, {'(', ')', ' '}), tour.id);
                testCase.verifySubstring(url, sprintf('%02d%%3A', sscanf(tour.id, 'chapter%d')), ...
                    'The chapter''s own page.');
                testCase.verifySubstring(tour.steps(1).text, ['](' url ')'], ...
                    [tour.id ': the welcome step should link to its chapter.']);
            end
        end

        function everyTreeMenuItemShownIsInTheTreesMenu(testCase)
        %EVERYTREEMENUITEMSHOWNISINTHETREESMENU  Before List events, Apply
        %   Template and Apply to All, the tour shows the click in the tree:
        %   on the node, then on the item of its menu, found there by its
        %   label (AlakazamTour.menuItemOf). The tree's page lists the items
        %   (alakazam-tree.js, CONTEXT_ITEMS); a relabelled item would leave
        %   the arrow on the node with nowhere to go.
            page = fileread(fullfile(testCase.Root, 'src', 'webtree', 'src', 'alakazam-tree.js'));
            kinds = {};
            for tour = testCase.Tours
                for k = 1:numel(tour.steps)
                    d = tour.steps(k).does;
                    if ~isempty(d)
                        kinds{end + 1} = d.kind; %#ok<AGROW>
                    end
                end
            end
            used = unique(kinds);
            items = cellfun(@AlakazamTour.menuItemOf, used, 'UniformOutput', false);
            items = items(~cellfun(@isempty, items));
            testCase.verifyNotEmpty(items, 'The tours use the tree''s menu.');
            for item = items
                testCase.verifySubstring(page, sprintf('label: ''%s''', item{1}), item{1});
            end
        end

        function everyPointedControlIsNamedInBold(testCase)
        %EVERYPOINTEDCONTROLISNAMEDINBOLD  The tour points at what its text
        %   tells the user to click (demoTours' point), named as the manual
        %   names a control: in bold. A point the text does not name would
        %   show the user a click nobody asked for.
            pointed = 0;
            for tour = testCase.Tours
                for k = 1:numel(tour.steps)
                    s = tour.steps(k);
                    if isempty(s.point)
                        continue;
                    end
                    pointed = pointed + 1;
                    testCase.verifySubstring(s.text, ['**' s.point '**'], ...
                        sprintf('%s step %d points at %s', tour.id, k, s.point));
                end
            end
            testCase.verifyGreaterThan(pointed, 0, 'The tours point at something.');
        end

        function theMarksPairUp(testCase)
        %THEMARKSPAIRUP  A step's text is drawn as the manual is
        %   (AlakazamTour.html): **bold**, *italic* and `code`, each within
        %   one paragraph. A mark left open would show as a stray star or
        %   backtick, or run the emphasis on to the paragraph's end. Titles
        %   and summaries are shown as plain text, so they carry no marks.
            for tour = testCase.Tours
                testCase.verifyFalse(contains(tour.summary, {'*', '`'}), [tour.id ' summary']);
                for k = 1:numel(tour.steps)
                    s = tour.steps(k);
                    where = sprintf('%s step %d', tour.id, k);
                    testCase.verifyFalse(contains(s.title, {'*', '`'}), [where ' title']);
                    for p = strsplit(s.text, [newline newline])
                        paragraph = p{1};
                        testCase.verifyEqual(mod(count(paragraph, '`'), 2), 0, ...
                            [where ': a backtick left open in "' paragraph '"']);
                        plain = regexprep(paragraph, '`[^`]*`', '');   % code is not emphasis
                        testCase.verifyEqual(mod(count(plain, '**'), 2), 0, ...
                            [where ': a ** left open in "' paragraph '"']);
                        testCase.verifyEqual(mod(count(erase(plain, '**'), '*'), 2), 0, ...
                            [where ': a * left open in "' paragraph '"']);
                    end
                end
            end
        end

        function noTextUsesADash(testCase)
        %NOTEXTUSESADASH  The project writes no em dash, and no " -- "
        %   standing in for one, in anything a reader sees.
            for tour = testCase.Tours
                texts = [{tour.title, tour.summary}, {tour.steps.title}, {tour.steps.text}];
                for t = texts
                    testCase.verifyFalse(contains(t{1}, char(8212)) || contains(t{1}, ' -- '), ...
                        sprintf('%s: "%s"', tour.id, t{1}));
                end
            end
        end

        function everyOutlinedButtonIsOnTheRibbon(testCase)
            buttons = testCase.ribbonButtons();
            for tour = testCase.Tours
                for k = 1:numel(tour.steps)
                    id = tour.steps(k).highlight;
                    if ~isempty(id)
                        testCase.verifyTrue(ismember(id, buttons), ...
                            sprintf('%s step %d outlines "%s", which the ribbon does not have.', ...
                            tour.id, k, id));
                    end
                end
            end
        end

        function everyPressedButtonIsOnTheRibbonAndRouted(testCase)
            buttons = testCase.ribbonButtons();
            routed = testCase.routedActions();
            for tour = testCase.Tours
                for k = 1:numel(tour.steps)
                    s = tour.steps(k).does;
                    if ~isempty(s) && strcmp(s.kind, 'ribbon')
                        where = sprintf('%s step %d presses "%s"', tour.id, k, s.button);
                        testCase.verifyTrue(ismember(s.button, buttons), [where ', not on the ribbon.']);
                        testCase.verifyTrue(ismember(s.button, routed), [where ', which onRibbonAction does not handle.']);
                    end
                end
            end
        end

        function theTourButtonIsOnTheRibbonAndRouted(testCase)
            testCase.verifyTrue(ismember('tour', testCase.ribbonButtons()));
            testCase.verifyTrue(ismember('tour', testCase.routedActions()));
        end

        function everyStepRunIsATransformationWithTheTemplatesSettings(testCase)
        %EVERYSTEPRUNISATRANSFORMATIONWITHTHETEMPLATESSETTINGS  A step's
        %   button is a transformation's, and the template node its dialog is
        %   given is that transformation's: the node numbers are positions,
        %   which a reordered template would shift.
            for tour = testCase.Tours
                for k = 1:numel(tour.steps)
                    s = tour.steps(k).does;
                    if isempty(s) || ~strcmp(s.kind, 'transform')
                        continue;
                    end
                    where = sprintf('%s step %d (%s)', tour.id, k, s.entry);
                    [~, transformId] = fileparts(s.entry);
                    manifest = fullfile(testCase.Root, 'src', 'Transformations', transformId, ...
                        [transformId '.json']);
                    testCase.assertTrue(isfile(manifest), [where ': no such transformation.']);
                    entry = jsondecode(fileread(manifest)).Entry;
                    testCase.verifyEqual(s.entry, entry, where);
                    testCase.verifyEqual(tour.steps(k).highlight, ['transform:' entry], ...
                        [where ': the step outlines another button than it presses.']);
                    if s.templateNode > 0
                        nodes = readTemplateFile(fullfile(testCase.Root, s.template));
                        testCase.assertLessThanOrEqual(s.templateNode, numel(nodes), where);
                        testCase.verifyEqual(nodes(s.templateNode).transformId, transformId, ...
                            [where ': the template node is another step''s.']);
                    end
                end
            end
        end

        function everyNodeAStepWorksOnIsMadeBeforeIt(testCase)
        %EVERYNODEASTEPWORKSONISMADEBEFOREIT  Followed with Next from the
        %   start, no step finds its node missing: each is the recording, or
        %   made by a step before it, as the step's label predicts.
            for tour = testCase.Tours
                made = {{}};   % the recording
                for k = 1:numel(tour.steps)
                    s = tour.steps(k).does;
                    if isempty(s) || ~iscell(s.node)
                        continue;
                    end
                    where = sprintf('%s step %d works on %s', tour.id, k, strjoin([{'the recording'}, s.node], ' > '));
                    testCase.verifyTrue(any(cellfun(@(p) isequal(p, s.node), made)), ...
                        [where ', which no step before it makes.']);
                    switch s.kind
                        case 'transform'
                            [~, transformId] = fileparts(s.entry);
                            made{end + 1} = [s.node, {transformId}]; %#ok<AGROW>
                        case 'template'
                            made = [made, DemoToursTest.templatePaths( ...
                                fullfile(testCase.Root, s.template), s.node)]; %#ok<AGROW>
                    end
                end
            end
        end

        function everyTemplateIsInTheLibrary(testCase)
            for tour = testCase.Tours
                for k = 1:numel(tour.steps)
                    s = tour.steps(k).does;
                    if ~isempty(s) && ~isempty(s.template)
                        testCase.verifyTrue(isfile(fullfile(testCase.Root, s.template)), ...
                            sprintf('%s step %d: %s', tour.id, k, s.template));
                    end
                end
            end
        end

        function everyTourSaysWhichRecordingsItNeeds(testCase)
            for tour = testCase.Tours
                testCase.verifyNotEmpty(tour.dataFolder, tour.id);
                testCase.verifyNotEmpty(tour.dataPattern, tour.id);
                testCase.verifyGreaterThanOrEqual(tour.dataCount, 1, tour.id);
            end
        end
    end

    methods (Access = private)
        function ids = ribbonButtons(testCase)
        %RIBBONBUTTONS  Every button id on the ribbon: the fixed ones its
        %   source names, and one per transformation, as transformationGroups
        %   makes them ('transform:' and the manifest's Entry).
            source = fileread(fullfile(testCase.Root, 'src', 'AlakazamRibbon.m'));
            fixed = regexp(source, 'struct\(''id'', ''(\w+)''', 'tokens');
            ids = cellfun(@(t) t{1}, fixed, 'UniformOutput', false);
            manifests = dir(fullfile(testCase.Root, 'src', 'Transformations', '*', '*.json'));
            for k = 1:numel(manifests)
                m = jsondecode(fileread(fullfile(manifests(k).folder, manifests(k).name)));
                if isfield(m, 'Entry')
                    ids{end + 1} = ['transform:' m.Entry]; %#ok<AGROW>
                end
            end
        end

        function actions = routedActions(testCase)
        %ROUTEDACTIONS  The fixed actions Alakazam.onRibbonAction handles.
            source = fileread(fullfile(testCase.Root, 'src', '@Alakazam', 'onRibbonAction.m'));
            found = regexp(source, 'case ''(\w+)''', 'tokens');
            actions = cellfun(@(t) t{1}, found, 'UniformOutput', false);
        end
    end

    methods (Static, Access = private)
        function paths = templatePaths(file, below)
        %TEMPLATEPATHS  The path of every node a template makes when applied
        %   to the node BELOW: its labels are the steps' transformation ids,
        %   each below its parent's (readTemplateFile's PARENT, -1 for the
        %   node the template is applied to).
            nodes = readTemplateFile(file);
            paths = cell(1, numel(nodes));
            for k = 1:numel(nodes)
                if nodes(k).parent < 1
                    parentPath = below;
                else
                    parentPath = paths{nodes(k).parent};
                end
                paths{k} = [reshape(parentPath, 1, []), {nodes(k).transformId}];
            end
        end
    end
end
