classdef JavaSupport
%JAVASUPPORT  Java for Alakazam, and a guide to installing it where MATLAB
%   has none.
%
%   MATLAB can be installed without Java: a clean installation of R2026a
%   may have none. Parts of Alakazam (reading plugin archives, AutoEyeICA's
%   data keys) and of EEGLAB, which it is built on, use Java, and the
%   first of them to run then stops with MATLAB's
%   own message, which says what to install but not how. MathWorks provides
%   Java as an add-on, "MATLAB Support for OpenJDK": free, installed for the
%   one user, with no administrator rights, and found by MATLAB by itself
%   the next time it starts. Java only starts with MATLAB, so a restart is
%   part of installing it.
%
%   OK = JavaSupport.ensure() is true when this MATLAB has Java. When it has
%   none, it shows the guide (JavaSupport.ask) and is true only when the
%   user chooses to start without it; startAlakazam stops otherwise. Name-
%   value options, for tests: 'HasJava', @() true or false (default: usejava
%   jvm); 'Ask', @() 'continue' or 'stop' (default: JavaSupport.ask).
%
%   ANSWER = JavaSupport.ask() shows the guide, a page drawn as the manual is
%   (JavaSupport.html), and waits: three numbered steps, the one to do now
%   marked, and an animated arrow on the button to press. Install runs
%   JavaSupport.install and moves the guide on to the next step. ANSWER is
%   'continue' (Start without Java) or 'stop' (Close, or the window closed).
%
%   [HOW, DETAIL] = JavaSupport.install() fetches the add-on's installer
%   file (InstallerUrl) into the temporary folder and opens it in MATLAB,
%   which shows MathWorks' installer: HOW is 'installer'. When that fails
%   (no network, a proxy), it opens the add-on's page (PageUrl) in the
%   system's browser instead, to download it from there: HOW is 'page',
%   DETAIL the reason. Name-value options, for tests: 'Download',
%   @(url, file); 'Open', @(file); 'Browse', @(url); 'Folder'.
%
%   See also STARTALAKAZAM, USEJAVA.

    properties (Constant)
        % MathWorks' installer file for the add-on, which MATLAB opens with
        % its own installer.
        InstallerUrl = ['https://www.mathworks.com/matlabcentral/mlc-downloads/downloads/' ...
            '145c78e6-e144-47cc-8514-bc436c439ad7/bd336560-0006-4134-b316-5b713c8652e2/' ...
            'packages/mlpkginstall']
        % The add-on's page on File Exchange, with a Download button.
        PageUrl = 'https://www.mathworks.com/matlabcentral/fileexchange/180823-matlab-support-for-openjdk'
        % What the installer file is called once fetched: its extension is
        % what makes MATLAB open it with the installer.
        InstallerFile = 'matlabsupportforopenjdk.mlpkginstall'
    end

    methods (Static)
        function ok = ensure(varargin)
        %ENSURE  True when Java is there, or the user starts without it.
            parsed = inputParser();
            parsed.addParameter('HasJava', @() usejava('jvm'), @(f) isa(f, 'function_handle'));
            parsed.addParameter('Ask', @JavaSupport.ask, @(f) isa(f, 'function_handle'));
            parsed.parse(varargin{:});
            if parsed.Results.HasJava()
                ok = true;
                return;
            end
            ok = strcmp(parsed.Results.Ask(), 'continue');
        end

        function answer = ask()
        %ASK  The guide, until the user closes it (see the class header).
            answer = 'stop';
            fig = uifigure('Name', 'Alakazam needs Java', 'Position', [100 100 560 500], ...
                'Resize', 'off');
            movegui(fig, 'center');
            % This opens before Alakazam sets its path up, so fitOnScreen's
            % folder is added here: on a small or scaled screen a centred
            % window can still reach above it, title bar and all.
            addpath(fullfile(fileparts(mfilename('fullpath')), 'Support'));
            fig.Position = fitOnScreen(fig.Position);
            grid = uigridlayout(fig, [1 1], 'Padding', [0 0 0 0]);
            page = uihtml(grid, 'HTMLSource', fullfile(fileparts(mfilename('fullpath')), ...
                'JavaSupport.html'), 'Data', struct('stage', 'ask', 'detail', ''), ...
                'HTMLEventReceivedFcn', @(~, evt) onEvent(evt));
            fig.CloseRequestFcn = @(~, ~) uiresume(fig);
            uiwait(fig);
            % Closed here, not by an onCleanup: the page's callback is a
            % nested function, which keeps this whole workspace alive, an
            % onCleanup in it included, for as long as the window is open.
            % The window stayed open after Start without Java.
            if isvalid(fig)
                delete(fig);
            end

            function onEvent(evt)
                switch evt.HTMLEventName
                    case 'install'
                        [how, detail] = JavaSupport.install();
                        page.Data = struct('stage', how, 'detail', detail);
                    case 'continue'
                        answer = 'continue';
                        uiresume(fig);
                    case 'close'
                        uiresume(fig);
                end
            end
        end

        function [how, detail] = install(varargin)
        %INSTALL  Open MathWorks' installer for the add-on, or its page (see
        %   the class header).
            parsed = inputParser();
            parsed.addParameter('Download', @(url, file) websave(file, url), @(f) isa(f, 'function_handle'));
            parsed.addParameter('Open', @(file) open(file), @(f) isa(f, 'function_handle'));
            parsed.addParameter('Browse', @(url) web(url, '-browser'), @(f) isa(f, 'function_handle'));
            parsed.addParameter('Folder', tempdir, @(v) ischar(v) || isstring(v));
            parsed.parse(varargin{:});
            opts = parsed.Results;
            file = fullfile(char(opts.Folder), JavaSupport.InstallerFile);
            try
                opts.Download(JavaSupport.InstallerUrl, file);
                opts.Open(file);
                how = 'installer';
                detail = '';
            catch err
                opts.Browse(JavaSupport.PageUrl);
                how = 'page';
                detail = err.message;
            end
        end
    end
end
