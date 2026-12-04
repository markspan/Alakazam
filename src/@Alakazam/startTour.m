function startTour(this, tour)
%STARTTOUR  Open the guided tour TOUR (one element of demoTours) on this
%   window, at its first step. The workspace the tour works in must be open
%   already: onTour and startAlakazamTour open it (prepareDemoWorkspace).
%   One tour at a time: a tour already open is closed first.
%
%   See also ONTOUR, ALAKAZAMTOUR, STARTALAKAZAMTOUR.
    if ~isempty(this.TourWindow) && isvalid(this.TourWindow)
        delete(this.TourWindow);
    end
    this.TourWindow = AlakazamTour(this, tour);
end
