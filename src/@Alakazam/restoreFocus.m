function restoreFocus(this)
%RESTOREFOCUS  Bring MainFigure back to front/focus after running a
%   transformation. Once a transformation's dialog closes, or a window of
%   EEGLAB's (the older kind of figure), the focus can land on the MATLAB
%   desktop instead of back on the application. Called after every
%   transformation (success or failure), harmless for ones that never showed a
%   dialog at all.
    figure(this.MainFigure);
end
