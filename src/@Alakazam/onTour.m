function onTour(this)
%ONTOUR  Ribbon callback ('tour'): pick a guided tour, open its workspace and
%   start it (startTour).
%
%   A TOUR HAS A WORKSPACE OF ITS OWN (prepareDemoWorkspace): copies of the
%   example recordings in a scratch folder, so every node and report the
%   tour makes lands there and nothing of the user's is touched. Opening it
%   replaces the workspace in this window, as Open WorkSpace does, which is
%   why the question says how to get back and that unsaved settings and
%   grouping go with it, as they would with Open WorkSpace.
%
%   The example data is Luck's (downloadLuckData), downloaded on first use
%   after asking: it is large, and the repository does not carry it.
%
%   See also STARTTOUR, DEMOTOURS, PREPAREDEMOWORKSPACE, STARTALAKAZAMTOUR.
    tours = demoTours();
    prompt = sprintf(['A guided tour shows Alakazam at work, a step at a time, on example ' ...
        'recordings.\n\n%s\n\nThe tour opens a workspace of its own in this window, ' ...
        'with copies of the recordings, so nothing of yours is touched. Settings or ' ...
        'grouping changed since you last pressed Save WorkSpace are not kept; Open ' ...
        'WorkSpace brings your own workspace back afterwards.'], ...
        strjoin(arrayfun(@(t) sprintf('%s: %s', t.title, t.summary), tours, ...
        'UniformOutput', false), newline));
    options = [{tours.title}, {'Cancel'}];
    choice = uiconfirm(this.MainFigure, prompt, 'Guided tour', 'Options', options, ...
        'DefaultOption', 1, 'CancelOption', numel(options), 'Icon', 'info');
    tour = tours(strcmp({tours.title}, choice));
    if isempty(tour)
        return;   % Cancel
    end

    % downloadLuckData lives at the repository root, which is not on the
    % path; it is found from the current folder.
    restoreDir = this.enterRepoRoot(); %#ok<NASGU>  restores the folder on return
    try
        wksp = prepareDemoWorkspace(tour, this.RepoRoot, ...
            'Ask', @(question) askToDownload(this.MainFigure, question), ...
            'Download', @() downloadExampleData(this.MainFigure));
    catch err
        uialert(this.MainFigure, err.message, 'Could not start the tour', 'Icon', 'warning');
        return;
    end
    if isempty(wksp)
        return;   % the download was declined
    end

    this.Workspace.load(wksp);
    this.startTour(tour);
end

% ======================================================================= %
function ok = askToDownload(fig, question)
%ASKTODOWNLOAD  QUESTION about the example data, in the main window.
    answer = uiconfirm(fig, question, 'Example data', 'Options', {'Download', 'Cancel'}, ...
        'DefaultOption', 1, 'CancelOption', 2, 'Icon', 'question');
    ok = strcmp(answer, 'Download');
end

function downloadExampleData(fig)
%DOWNLOADEXAMPLEDATA  Luck's example data into Data/Luck, with the window
%   showing that it is busy: the download takes minutes, once.
    [restoreBusy, ~] = beginBusy(fig, ...
        'Downloading the example data. This takes a while, and is needed only once.'); %#ok<ASGLU>
    downloadLuckData();
end
