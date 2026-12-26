function text = textFromLines(value)
%TEXTFROMLINES  A uitextarea's Value (cellstr, one per line) back to a
%   single newline-joined char block -- the inverse of linesFromText.
    text = char(strjoin(string(value), newline));
end
