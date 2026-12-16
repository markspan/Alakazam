function fig = infoDialog(message, title)
%INFODIALOG  A message in a window of its own, with an OK button: what msgbox
%   and helpdlg showed, as a uifigure.
%
%   FIG = infoDialog(MESSAGE, TITLE) opens the window and returns at once,
%   as msgbox did: the message stays up until OK, the Return key or the
%   window's close box. MESSAGE is text, its lines separated by newlines; a
%   long one (a recording's list of events) scrolls.
%
%   WHY NOT MSGBOX. msgbox and helpdlg make a figure of the older kind (the
%   LEGACY-JAVA-GUI markers, migration.md), which the guided tour cannot
%   point into: its "click here" (TourPointer) is a uiimage, which only a
%   uifigure holds. List events, DefineBins and Apply to All each end on
%   such a message, and the tour points at its OK. Every other dialog of the
%   application is a uifigure already.
%
%   See also TOURPOINTER, CONFIRMACTION.
    lines = splitlines(string(message));
    rows = numel(lines);
    textHeight = min(max(rows, 2) * 17 + 14, 340);
    fig = uifigure('Name', char(title), 'Position', [100 100 420 textHeight + 66], ...
        'Resize', 'off', 'WindowStyle', 'normal');
    movegui(fig, 'center');
    fig.Position = fitOnScreen(fig.Position);   % a long message can be taller than a laptop screen
    grid = uigridlayout(fig, [2 1], 'RowHeight', {'1x', 30}, 'Padding', [14 12 14 12], ...
        'RowSpacing', 10);
    if rows > 16
        uitextarea(grid, 'Value', cellstr(lines), 'Editable', 'off');
    else
        uilabel(grid, 'Text', cellstr(lines), 'WordWrap', 'on', 'VerticalAlignment', 'top');
    end
    buttons = uigridlayout(grid, [1 2], 'ColumnWidth', {'1x', 90}, 'Padding', [0 0 0 0]);
    ok = uibutton(buttons, 'Text', 'OK', 'ButtonPushedFcn', @(~, ~) delete(fig));
    ok.Layout.Column = 2;
    fig.KeyPressFcn = @(~, event) closeOnReturn(fig, event);
    try
        focus(ok);
    catch
        % Before R2022a: no focus to give; the close box and OK still work.
    end
end

function closeOnReturn(fig, event)
    if any(strcmp(event.Key, {'return', 'escape'}))
        delete(fig);
    end
end
