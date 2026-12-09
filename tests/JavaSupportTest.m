classdef JavaSupportTest < matlab.unittest.TestCase
%JAVASUPPORTTEST  The guide to installing Java where MATLAB has none
%   (JavaSupport): it stays out of the way where there is Java, stops
%   startAlakazam unless the user chooses to go on without it, opens
%   MathWorks' installer for the add-on, or its page when the installer
%   cannot be fetched, and its window answers as its buttons say.
%
%   Nothing here downloads or installs anything: the fetching, opening and
%   browsing are stand-ins. This MATLAB has Java, so the case without it is
%   made with the 'HasJava' option.
%
%   Run with: runtests('tests/JavaSupportTest.m').
%
%   See also JAVASUPPORT, STARTALAKAZAM.

    methods (TestClassSetup)
        function addSourceToPath(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root, 'src')));
        end
    end

    methods (Test)
        function withJavaNothingIsAsked(testCase)
            asked = false;
            function answer = ask()
                asked = true;
                answer = 'stop';
            end
            testCase.verifyTrue(JavaSupport.ensure('HasJava', @() true, 'Ask', @ask));
            testCase.verifyFalse(asked);
        end

        function withoutJavaTheUserDecides(testCase)
            testCase.verifyTrue(JavaSupport.ensure('HasJava', @() false, 'Ask', @() 'continue'), ...
                'Start without Java: Alakazam starts.');
            testCase.verifyFalse(JavaSupport.ensure('HasJava', @() false, 'Ask', @() 'stop'), ...
                'Closed to install it: Alakazam does not start.');
        end

        function installOpensMathWorksInstaller(testCase)
            calls = {};
            function note(varargin)
                calls{end + 1} = varargin;
            end
            folder = tempname;
            [how, detail] = JavaSupport.install('Download', @(url, file) note('download', url, file), ...
                'Open', @(file) note('open', file), 'Browse', @(url) note('browse', url), ...
                'Folder', folder);

            testCase.verifyEqual(how, 'installer');
            testCase.verifyEmpty(detail);
            file = fullfile(folder, 'matlabsupportforopenjdk.mlpkginstall');
            testCase.verifyEqual(calls, {{'download', JavaSupport.InstallerUrl, file}, {'open', file}}, ...
                'Fetched, then opened: MATLAB opens an .mlpkginstall with its installer.');
        end

        function withoutTheInstallerItsPageOpens(testCase)
            browsed = {};
            function browse(url)
                browsed{end + 1} = url;
            end
            [how, detail] = JavaSupport.install('Download', @(~, ~) error('x:y', 'Could not connect.'), ...
                'Open', @(~) error('x:y', 'Not to be opened.'), 'Browse', @browse);

            testCase.verifyEqual(how, 'page');
            testCase.verifyEqual(detail, 'Could not connect.');
            testCase.verifyEqual(browsed, {JavaSupport.PageUrl});
        end

        function theAddressesAreMathWorks(testCase)
            for url = {JavaSupport.InstallerUrl, JavaSupport.PageUrl}
                testCase.verifyTrue(startsWith(url{1}, 'https://www.mathworks.com/matlabcentral/'), url{1});
            end
            testCase.verifySubstring(JavaSupport.InstallerUrl, '/packages/mlpkginstall');
            testCase.verifySubstring(JavaSupport.PageUrl, 'matlab-support-for-openjdk');
        end

        function theWindowAnswersAsItsButtonsSay(testCase)
        %THEWINDOWANSWERSASITSBUTTONSSAY  JavaSupport.ask waits; its page's
        %   buttons answer. A timer stands in for the page, sending what a
        %   button sends.
            testCase.verifyEqual(testCase.askAndPress('continue'), 'continue');
            testCase.verifyEmpty(findall(groot, 'Type', 'figure', 'Name', 'Alakazam needs Java'), ...
                'Answered: the window is closed.');
            testCase.verifyEqual(testCase.askAndPress('close'), 'stop');
            testCase.verifyEmpty(findall(groot, 'Type', 'figure', 'Name', 'Alakazam needs Java'));
        end
    end

    methods (Access = private)
        function answer = askAndPress(testCase, button)
        %ASKANDPRESS  JavaSupport.ask, with BUTTON pressed on its page.
            try
                probe = uifigure('Visible', 'off');
                delete(probe);
            catch err
                testCase.assumeFail(['A uifigure could not be created here: ' err.message]);
            end
            presser = timer('ExecutionMode', 'fixedSpacing', 'Period', 0.5, 'TasksToExecute', 60, ...
                'TimerFcn', @(src, ~) press(src));
            cleanup = onCleanup(@() delete(presser));
            start(presser);
            answer = JavaSupport.ask();

            function press(src)
                fig = findall(groot, 'Type', 'figure', 'Name', 'Alakazam needs Java');
                if isempty(fig)
                    return;
                end
                page = findall(fig(1), 'Type', 'uihtml');
                stop(src);
                page.HTMLEventReceivedFcn(page, struct('HTMLEventName', button, 'HTMLEventData', []));
            end
        end
    end
end
