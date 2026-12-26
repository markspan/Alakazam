function fig = infoDialog(message, title, icon)
%INFODIALOG  A message in a window of its own, with an OK button.
%
%   FIG = infoDialog(MESSAGE, TITLE) opens the window and returns at once: the
%   message stays up until OK, the Return key or the window's close box.
%   MESSAGE is text, its lines separated by newlines; a long one (a recording's
%   list of events) scrolls.
%
%   FIG = infoDialog(MESSAGE, TITLE, ICON) marks it as a 'warning' or an
%   'error'. uiwait(infoDialog(...)) waits until it is closed.
%
%   Every message of the application that is not tied to an open dialog comes
%   through here (a dialog uses uialert on itself). Not msgbox or warndlg: their
%   figure is of the older kind, which the guided tour cannot point into, since
%   its arrow (TourPointer) is a uiimage and only a uifigure holds one.
%   InfoDialogTest keeps them out.
%
%   See also CHOOSEACTION, CONFIRMACTION, ASKFORTEXT, MESSAGEWINDOW, TOURPOINTER.
    if nargin < 3; icon = ''; end
    [fig, ok] = messageWindow(message, title, {'OK'}, icon);
    ok.ButtonPushedFcn = @(~, ~) delete(fig);
    fig.KeyPressFcn = @(~, event) closeOnReturn(fig, event);
    focus(ok);
end

function closeOnReturn(fig, event)
    if any(strcmp(event.Key, {'return', 'escape'}))
        delete(fig);
    end
end
