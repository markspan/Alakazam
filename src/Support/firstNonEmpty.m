function v = firstNonEmpty(a, b)
%FIRSTNONEMPTY  A if non-empty, else B.
    if ~isempty(a); v = a; else; v = b; end
end
