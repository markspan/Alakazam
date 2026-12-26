function name = SubjectName(file, subject)
%SUBJECTNAME  How a subject's average is named in a message to the user, for
%   example "12_N400_preprocessed / Average25225213".
%
%   Every average is called "Average" plus a timestamp, so the name of its cache
%   FILE tells nobody whose it is. The recording it came from does: SUBJECT's
%   setname, else its filename. Without either it is the name of the file.
    [~, name] = fileparts(file);
    if nargin < 2 || ~isstruct(subject)
        return;
    end
    recording = textOf(subject, 'setname');
    if isempty(recording)
        [~, recording] = fileparts(textOf(subject, 'filename'));
    end
    if ~isempty(recording)
        name = sprintf('%s / %s', recording, name);
    end
end

function text = textOf(s, field)
%TEXTOF  S.(FIELD) as trimmed char, '' when absent or not text.
    text = '';
    if isfield(s, field) && (ischar(s.(field)) || isstring(s.(field)))
        text = strtrim(char(string(s.(field))));
    end
end
