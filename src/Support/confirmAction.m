function ok = confirmAction(fig, message, title, affirmative, negative, varargin)
%CONFIRMACTION  Ask the user to confirm something, keyboard-first.
%   OK = confirmAction(FIG, MESSAGE, TITLE, AFFIRMATIVE, NEGATIVE) shows a
%   modal two-button confirmation over FIG and returns true only when
%   AFFIRMATIVE was chosen. Closing the dialog, pressing Escape, or picking
%   NEGATIVE all return false, so a caller that ignores everything except a
%   true answer is behaving correctly.
%
%   Name-value arguments:
%     'Icon'    'question' (default), 'warning', 'info', ... as uiconfirm.
%
%   THE DEFAULT IS THE AFFIRMATIVE, which is worth stating plainly because
%   several of these confirmations guard something irreversible: Return
%   confirms a delete rather than cancelling it. That is the requested
%   behaviour and the ordinary convention for a dialog whose buttons say
%   what they do ("Yes, delete!" is not ambiguous about what Return will
%   do). Escape and the window's close button stand for NEGATIVE, so there is
%   always a keystroke that means no.
%
%   FIG may be anything; when it is not a uifigure (a startup path that runs
%   before the window exists, or a transformation with no handle to it) the
%   question gets a window of its own (see chooseAction).
%
%   See also CHOOSEACTION, INFODIALOG, ALAKAZAM/ONDELETENODE, WORKSPACE/RAWCLEAR.
    icon = 'question';
    for k = 1:2:numel(varargin)
        if strcmpi(varargin{k}, 'Icon')
            icon = varargin{k + 1};
        end
    end

    selection = chooseAction(fig, message, title, {affirmative, negative}, ...
        affirmative, negative, 'Icon', icon);

    % strcmp rather than a truthiness test: a dismissed dialog comes back as
    % the negative option, and anything else must not read as yes.
    ok = strcmp(selection, affirmative);
end
