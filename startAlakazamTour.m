function app = startAlakazamTour(tourId)
%STARTALAKAZAMTOUR  Start Alakazam on a guided tour.
%
%   app = startAlakazamTour() opens the tour of chapter 2 of Luck's Applied
%   ERP Data Analysis: one participant from the continuous EEG to the N400.
%   app = startAlakazamTour('chapter3') opens the tour of chapter 3: ten
%   participants and a grand average, then the report. demoTours lists the
%   tours.
%
%   A tour runs in a workspace of its own, on copies of the chapter's own
%   recordings, so nothing of yours is touched.
%   The data is downloaded into Data/Luck the first time, after asking (see
%   DATA.md). Inside a running Alakazam, the Tour button on the Alakazam
%   tab does the same.
%
%   Run it from the repository root, as startAlakazam:
%       startAlakazamTour
%
%   See also STARTALAKAZAM, DEMOTOURS, ALAKAZAMTOUR, DOWNLOADLUCKDATA.
    if nargin < 1
        tourId = 'chapter2';
    end
    here = fileparts(mfilename('fullpath'));
    addpath(fullfile(here, 'src'), fullfile(here, 'src', 'Demo'));

    tours = demoTours();
    tour = tours(strcmp({tours.id}, char(tourId)));
    if isempty(tour)
        error('Alakazam:startAlakazamTour', 'There is no tour "%s". The tours are: %s.', ...
            char(tourId), strjoin({tours.id}, ', '));
    end

    % downloadLuckData is beside this file, at the repository root.
    wksp = prepareDemoWorkspace(tour, here, 'Download', @() downloadLuckData());
    if isempty(wksp)
        app = [];
        return;   % the download was declined
    end
    app = startAlakazam(wksp);
    if isempty(app)
        return;   % this MATLAB has no Java, and the user went to install it
    end
    app.startTour(tour);
end
