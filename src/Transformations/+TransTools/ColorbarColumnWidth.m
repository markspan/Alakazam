function w = ColorbarColumnWidth()
%COLORBARCOLUMNWIDTH  Pixel width every TransTools.AddSharedColorbar
%   caller should reserve for its own colorbar column.
%
%   A colorbar's own bar + tick numbers fit comfortably in ~56px, but its
%   .Label (its own axis title, e.g. "Amplitude (\muV)", set by
%   AddSharedColorbar's own LABELTEXT) is a SEPARATE element positioned
%   outside the bar+ticks, rotated 90 degrees for a vertical colorbar. The
%   column has to hold that too: too narrow, it clips the label silently,
%   since a grid cell crops whatever overflows it.
%
%   One shared constant, not five independently re-guessed numbers, so a
%   future caller starts from a value already wide enough for a real
%   label instead of re-discovering this the same way.
%
%   100 (still not quite enough once the label's own FontSize grew --
%   see AddSharedColorbar's own cb.Label.FontSize) doubled to 200 on
%   request.
%
%   See also TRANSTOOLS.ADDSHAREDCOLORBAR.
    w = 200;
end
