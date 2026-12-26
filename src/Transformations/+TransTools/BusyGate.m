function BusyGate(action, varargin)
%BUSYGATE  Drive the app's busy indicator from inside a transformation,
%   when there is an app. ACTION is 'suspend', 'resume', 'message' with the
%   new text, or 'progress' with the fraction of the work done:
%
%       TransTools.BusyGate('message', 'Building the head model...');
%
%       TransTools.BusyGate('progress', 0);        % before the loop
%       for k = 1:n
%           ...
%           TransTools.BusyGate('progress', k / n);
%       end
%
%   PROGRESS turns the app's indicator into a bar filled to that fraction,
%   with the time left, and 1 turns it back into the spinner (busyGate has
%   the details). Report on every pass: redraws are rate-limited there, so
%   the loop is not slowed. A loop that may end without reaching 1 (every
%   item skipped, say) reports 1 after it.
%
%   RELABELLING MATTERS for a transformation whose slow phase is not the
%   one the app's own generic "Running <id>..." names -- building a source
%   forward model, say, which takes twenty seconds before anything is
%   computed. Same reasoning as beginBusy's own updateFcn, but reachable
%   from inside a transformation, where beginBusy itself must NOT be called:
%   beginBusy opens the global gate and would seize it from the app.
%
%   A transformation invoked interactively opens its own options dialog,
%   and the app has already raised "Running <id>..." by then. That
%   indicator has to step aside for the dialog: on a local MATLAB the two
%   merely coexist untidily, but in MATLAB Online the modal progress dialog
%   covers the settings outright and has to be dismissed by hand before
%   anything can be entered. TransTools.InitGuard suspends it when a
%   transformation is entered interactively; TransformSettings.set resumes
%   it once the settings have been accepted and real work begins.
%
%   The indicator itself lives in src/Support/busyGate.m, which is part of
%   the UI layer. Transformations must stay runnable without that layer
%   loaded -- headless scripts and most of the test suite put only
%   src/Transformations on the path -- so its absence is a supported state
%   and this quietly does nothing.
%
%   It is looked up on every call and not remembered, because the path can
%   change within a session, in either direction: the app adds the UI layer,
%   and one test class may have it on the path while the next does not. That
%   costs about 0.1 ms per call.
%
%   See also BUSYGATE, TRANSTOOLS.INITGUARD, TRANSFORMSETTINGS.
    if exist('busyGate', 'file') == 2
        busyGate(action, varargin{:});
    end
end
