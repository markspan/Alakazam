function v = FieldOr(s, name, default)
%FIELDOR  S.(NAME) if S is a struct with that field non-empty, else DEFAULT.
%   The "read an options struct field with a fallback" one-liner every
%   transformation needs when parsing its own OPTS.
    if isstruct(s) && isfield(s, name) && ~isempty(s.(name))
        v = s.(name);
    else
        v = default;
    end
end
