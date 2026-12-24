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
        Ways    % every way through each tour: AlakazamTour.variants, its id saying which
    end

    methods (TestClassSetup)
        function addSourceToPath(testCase)
            testCase.Root = fileparts(fileparts(mfilename('fullpath')));
            for p = {fullfile(testCase.Root, 'src', 'Demo'), fullfile(testCase.Root, 'src', 'Support')}
                testCase.applyFixture(matlab.unittest.fixtures.PathFixture(p{1}));
            end
            testCase.Tours = demoTours();
            % A tour with a choice is followed one way or another (demoTours,
            % A CHOICE): the checks of the steps are made on each way.
            ways = {};
            for tour = testCase.Tours
                [resolved, picks] = AlakazamTour.variants(tour);
                for k = 1:numel(resolved)
                    way = resolved{k};
                    names = fieldnames(picks{k});
                    if ~isempty(names)
                        way.id = sprintf('%s (%s)', tour.id, strjoin(cellfun(@(n) ...
                            sprintf('%s=%s', n, picks{k}.(n)), names, 'UniformOutput', false), ', '));
                    end
                    ways{end + 1} = way; %#ok<AGROW>
                end
            end
            testCase.Ways = [ways{:}];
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
            for tour = testCase.Ways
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
            for tour = testCase.Ways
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
            for tour = testCase.Ways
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
            for tour = testCase.Ways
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
            for tour = testCase.Ways
                texts = [{tour.title, tour.summary}, {tour.steps.title}, {tour.steps.text}];
                for t = texts
                    testCase.verifyFalse(contains(t{1}, char(8212)) || contains(t{1}, ' -- '), ...
                        sprintf('%s: "%s"', tour.id, t{1}));
                end
            end
        end

        function everyOutlinedButtonIsOnTheRibbon(testCase)
        %EVERYOUTLINEDBUTTONISONTHERIBBON  Alakazam's own, or the button of a
        %   plugin the tour has installed in a step before.
            buttons = testCase.ribbonButtons();
            for tour = testCase.Ways
                for k = 1:numel(tour.steps)
                    id = tour.steps(k).highlight;
                    if ~isempty(id)
                        testCase.verifyTrue(ismember(id, [buttons, pluginButtons(tour.steps(1:k - 1))]), ...
                            sprintf('%s step %d outlines "%s", which the ribbon does not have.', ...
                            tour.id, k, id));
                    end
                end
            end
        end

        function everyPressedButtonIsOnTheRibbonAndRouted(testCase)
            buttons = testCase.ribbonButtons();
            routed = testCase.routedActions();
            for tour = testCase.Ways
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
        %   which a reordered template would shift. A plugin's step comes
        %   after the step that installs the plugin; its manifest is in the
        %   plugin's own repository, not here.
            for tour = testCase.Ways
                for k = 1:numel(tour.steps)
                    s = tour.steps(k).does;
                    if isempty(s) || ~strcmp(s.kind, 'transform')
                        continue;
                    end
                    where = sprintf('%s step %d (%s)', tour.id, k, s.entry);
                    [~, transformId] = fileparts(s.entry);
                    manifest = fullfile(testCase.Root, 'src', 'Transformations', transformId, ...
                        [transformId '.json']);
                    if isfile(manifest)
                        entry = jsondecode(fileread(manifest)).Entry;
                    else
                        testCase.assertTrue(ismember(['transform:' s.entry], ...
                            pluginButtons(tour.steps(1:k - 1))), ...
                            [where ': no such transformation, and no plugin installed before it.']);
                        entry = [transformId '.m'];
                    end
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
            for tour = testCase.Ways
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
            for tour = testCase.Ways
                for k = 1:numel(tour.steps)
                    s = tour.steps(k).does;
                    if ~isempty(s) && ~isempty(s.template)
                        testCase.verifyTrue(isfile(fullfile(testCase.Root, s.template)), ...
                            sprintf('%s step %d: %s', tour.id, k, s.template));
                    end
                end
            end
        end

        function everyChoiceComesBeforeTheStepsThatFollowIt(testCase)
        %EVERYCHOICECOMESBEFORETHESTEPSTHATFOLLOWIT  A step 'when' an option
        %   is picked names a choice made at a step before it, and an option
        %   that choice offers; and every option of a choice gives the same
        %   tokens, so that each way through fills in the same ones. The
        %   window stays at the choice when another option is picked, which
        %   holds only when no step before it depends on it.
            choices = 0;
            for tour = testCase.Tours
                offered = struct();
                for k = 1:numel(tour.steps)
                    s = tour.steps(k);
                    where = sprintf('%s step %d', tour.id, k);
                    if ~isempty(s.when)
                        parts = strsplit(s.when, '=');
                        testCase.verifyNumElements(parts, 2, [where ': when is NAME=VALUE.']);
                        testCase.verifyTrue(isfield(offered, parts{1}) && ...
                            any(strcmp(offered.(parts{1}), parts{end})), ...
                            sprintf('%s is for %s, which no step before it offers.', where, s.when));
                    end
                    if isempty(s.choice)
                        continue;
                    end
                    choices = choices + 1;
                    c = s.choice;
                    values = {c.options.value};
                    testCase.verifyGreaterThanOrEqual(numel(values), 2, [where ': a choice of one.']);
                    testCase.verifyEqual(numel(unique(values)), numel(values), [where ': an option twice.']);
                    testCase.verifyTrue(all(~cellfun(@isempty, {c.options.label})), [where ': an option without a label.']);
                    tokens = arrayfun(@(o) sort(fieldnames(o.tokens))', c.options, 'UniformOutput', false);
                    testCase.verifyTrue(all(cellfun(@(t) isequal(t, tokens{1}), tokens)), ...
                        [where ': the options give different tokens.']);
                    offered.(c.name) = values;
                end
            end
            testCase.verifyGreaterThan(choices, 0, 'The tours offer a choice.');
        end

        function noTokenIsLeftToFillIn(testCase)
        %NOTOKENISLEFTTOFILLIN  Followed any way, every {TOKEN} of a step is
        %   filled in by a choice before it (AlakazamTour.resolve): one left
        %   would show as {filter} in the window, or look for a node of that
        %   name.
            for tour = testCase.Ways
                for k = 1:numel(tour.steps)
                    s = tour.steps(k);
                    parts = {s.text, s.highlight};
                    if ~isempty(s.does)
                        parts = [parts, {s.does.entry, s.does.template}]; %#ok<AGROW>
                        if iscell(s.does.node)
                            parts = [parts, s.does.node]; %#ok<AGROW>
                        end
                    end
                    left = regexp(strjoin(parts, ' '), '\{\w+\}', 'match');
                    testCase.verifyEmpty(left, sprintf('%s step %d leaves %s to fill in.', ...
                        tour.id, k, strjoin(left, ', ')));
                end
            end
        end

        function theButterworthPresetIsForWhatTheTemplateMeasures(testCase)
        %THEBUTTERWORTHPRESETISFORWHATTHETEMPLATEMEASURES  Where a way
        %   through filters with the Butterworth plugin, its template's
        %   filter has the preset Zhang, Garrett and Luck (2024) give for the
        %   N400 measured as the template's first ERP Measure window measures
        %   it, and the cutoffs and 12 dB per octave that preset stands for:
        %   the plugin writes a preset's values into the settings on OK
        %   (Butterworth.fromPreset), and a template replays those.
            checked = 0;
            for tour = testCase.Ways
                for k = 1:numel(tour.steps)
                    s = tour.steps(k).does;
                    if isempty(s) || ~strcmp(s.kind, 'transform') || ~strcmp(s.entry, 'ButterworthFilter.m')
                        continue;
                    end
                    where = sprintf('%s step %d', tour.id, k);
                    nodes = readTemplateFile(fullfile(testCase.Root, s.template));
                    filter = nodes(s.templateNode).params;
                    measure = nodes(strcmp({nodes.transformId}, 'Measure')).params.windows;
                    if iscell(measure)
                        measure = measure{1};
                    end
                    measure = lower(measure(1).measure);
                    % "N400, mean amplitude: 0.2 to 10 Hz", a condition in brackets
                    % before the colon taken out first
                    preset = regexp(regexprep(filter.Preset, ' \(.*\):', ':'), ...
                        '^(\w+), (.+?): ([\d.]+) to ([\d.]+) Hz$', 'tokens', 'once');
                    testCase.assertNotEmpty(preset, [where ': "' filter.Preset '" is not a preset''s label.']);
                    testCase.verifyEqual(preset{1}, 'N400', [where ': the preset is for another component.']);
                    testCase.verifyEqual(preset{2}, measure, [where ': the preset is for another measure.']);
                    testCase.verifyEqual([filter.HighpassHz, filter.LowpassHz], str2double(preset(3:4)), where);
                    testCase.verifyTrue(filter.Highpass && filter.Lowpass, where);
                    testCase.verifyEqual(char(filter.Rolloff), '12', where);
                    checked = checked + 1;
                end
            end
            testCase.verifyGreaterThan(checked, 0, 'A way through filters with Butterworth.');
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

% ======================================================================= %
function buttons = pluginButtons(steps)
%PLUGINBUTTONS  The ribbon buttons of the plugins STEPS install
%   ('transform:' and the entry of each installPlugin step): a step after
%   them may outline and press them.
    buttons = {};
    for k = 1:numel(steps)
        d = steps(k).does;
        if ~isempty(d) && strcmp(d.kind, 'installPlugin')
            buttons{end + 1} = ['transform:' d.entry]; %#ok<AGROW>
        end
    end
end
