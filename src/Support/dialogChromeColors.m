function [accentColor, bgColor] = dialogChromeColors()
%DIALOGCHROMECOLORS  The two colours every Alakazam dialog's own header
%   bar / OK button uses: ACCENTCOLOR (#4a7fc9, matching
%   AlakazamRibbon.html's .alz-tab-home) and BGCOLOR (uifigure's own
%   default Color, restated explicitly since a dialog's header bar needs
%   an actual value to contrast against, not just the implicit default).
%
%   Every dialog takes them from here. The dialogs' own header bar /
%   body-grid / button-row construction is not shared: it varies enough per
%   dialog (size, row count, extra widgets) that one generic template would
%   risk more than the duplication itself.
    accentColor = [0.290 0.498 0.788];
    bgColor     = [0.9608 0.9608 0.9608];
end
