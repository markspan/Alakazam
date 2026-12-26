function [fig, buttons, body] = messageWindow(message, title, labels, icon, parent)
%MESSAGEWINDOW  A small window with a message and a row of buttons: the frame
%   infoDialog, chooseAction and askForText share.
%
%   [FIG, BUTTONS, BODY] = messageWindow(MESSAGE, TITLE, LABELS, ICON, PARENT)
%   opens a uifigure showing MESSAGE (text, its lines separated by newlines)
%   above one button per entry of the cellstr LABELS, and returns at once. The
%   buttons do nothing yet: their callbacks are the caller's. BODY is the grid
%   that holds the message, with a second, empty row for anything the caller
%   adds below it.
%
%   ICON is 'warning', 'error' or anything else for no icon. PARENT is the
%   figure to open over, or [] for the middle of the screen.
%
%   A long message (a recording's list of events) gets a box that scrolls. The
%   height counts wrapped lines, since an error message is often one long one.
%
%   See also INFODIALOG, CHOOSEACTION, ASKFORTEXT.
    if nargin < 4; icon = ''; end
    if nargin < 5; parent = []; end
    LINE = 17;            % pixels per line of text
    CHARACTER = 6.6;      % pixels per character, on average
    lines = splitlines(string(message));
    labels = cellstr(labels);

    [symbol, colour] = symbolFor(icon);
    iconWidth = 34 * ~isempty(symbol);
    buttonWidths = max(90, 8 * strlength(string(labels)) + 24);
    width = max(420, sum(buttonWidths) + 10 * numel(labels) + 40);
    rows = sum(max(1, ceil(strlength(lines) * CHARACTER / (width - 28 - iconWidth))));
    textHeight = min(max(rows, 2) * LINE + 14, 340);

    fig = uifigure('Name', char(title), 'Resize', 'off', 'WindowStyle', 'normal', ...
        'Position', centredOn(parent, width, textHeight + 66));
    grid = uigridlayout(fig, [2 1], 'RowHeight', {'1x', 30}, 'Padding', [14 12 14 12], ...
        'RowSpacing', 10);

    body = uigridlayout(grid, [2 2], 'RowHeight', {'1x', 0}, 'ColumnWidth', {iconWidth, '1x'}, ...
        'Padding', [0 0 0 0], 'RowSpacing', 0, 'ColumnSpacing', 0);
    if ~isempty(symbol)
        mark = uilabel(body, 'Text', symbol, 'FontSize', 22, 'FontColor', colour, ...
            'VerticalAlignment', 'top', 'Tag', 'icon');
        mark.Layout.Row = 1;
        mark.Layout.Column = 1;
    end
    if rows > 16
        text = uitextarea(body, 'Value', cellstr(lines), 'Editable', 'off');
    else
        text = uilabel(body, 'Text', cellstr(lines), 'WordWrap', 'on', 'VerticalAlignment', 'top');
    end
    text.Layout.Row = 1;
    text.Layout.Column = 2;

    row = uigridlayout(grid, [1 numel(labels) + 1], 'Padding', [0 0 0 0], ...
        'ColumnWidth', [{'1x'}, num2cell(reshape(buttonWidths, 1, []))]);
    buttons = gobjects(1, numel(labels));
    for k = 1:numel(labels)
        buttons(k) = uibutton(row, 'Text', labels{k});
        buttons(k).Layout.Column = k + 1;
    end
end

function [symbol, colour] = symbolFor(icon)
    colour = [0 0 0];
    switch lower(char(icon))
        case 'warning'
            symbol = char(9888);          % the warning triangle
            colour = [0.80 0.48 0];
        case 'error'
            symbol = char(10006);         % a heavy cross
            colour = [0.75 0.10 0.10];
        otherwise
            symbol = '';
    end
end
