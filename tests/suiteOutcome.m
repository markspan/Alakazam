function [text, skipped] = suiteOutcome(results)
%SUITEOUTCOME  What a test run came to: "PASS p FAIL f SKIP s of n".
%   SKIPPED marks the results that were filtered by an assumption. A test
%   that stopped with an error is counted as failed only, although MATLAB
%   marks it as incomplete too, as it does a skipped one.
    failed  = [results.Failed];
    skipped = [results.Incomplete] & ~failed;
    text = sprintf('PASS %d FAIL %d SKIP %d of %d', ...
        nnz([results.Passed]), nnz(failed), nnz(skipped), numel(results));
end
