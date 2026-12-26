function answer = askForText(parent, prompt, title, initial)
%ASKFORTEXT  Ask for one line of text.
%
%   ANSWER = askForText(PARENT, PROMPT, TITLE, INITIAL) shows PROMPT above a
%   field that starts with the text INITIAL, over the figure PARENT ([] for the
%   middle of the screen), and waits. OK and the Return key give the text,
%   without the spaces around it. Cancel, Escape and the window's close box give
%   '', as an empty field does, so a caller acts only on text.
%
%   See also CHOOSEACTION, INFODIALOG, MESSAGEWINDOW.
    answer = '';
    typed = char(initial);
    [fig, buttons, body] = messageWindow(prompt, title, {'Cancel', 'OK'}, '', parent);
    fig.WindowStyle = 'modal';
    fig.Position(4) = 118;
    body.RowHeight = {'1x', 26};
    field = uieditfield(body, 'text', 'Value', typed, 'ValueChangingFcn', @(~, event) keep(event.Value));
    field.Layout.Row = 2;
    field.Layout.Column = [1 2];
    buttons(1).ButtonPushedFcn = @(~, ~) delete(fig);
    buttons(2).ButtonPushedFcn = @(~, ~) accept(field.Value);
    fig.KeyPressFcn = @(~, event) onKey(event);
    focus(field);
    uiwait(fig);

    function keep(value)
    %KEEP  What is in the field while it is being typed: its Value follows only
    %   when the field is left, which the Return key does not wait for.
        typed = value;
    end

    function accept(value)
        answer = strtrim(char(value));
        delete(fig);
    end

    function onKey(event)
        switch event.Key
            case 'return'
                accept(typed);
            case 'escape'
                delete(fig);
        end
    end
end
