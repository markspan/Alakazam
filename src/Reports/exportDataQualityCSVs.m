function [summaryCsv, trialCsv, smeCsv, provenanceCsv, blinkCsv, veogCsv] = exportDataQualityCSVs(entries, targetStem)
%EXPORTDATAQUALITYCSVS  Write the two long-format CSVs
%   generateDataQualityReport.m's own R code reads: TARGETSTEM +
%   "_quality.csv" (one row per subject x bin x channel: the channel's group,
%   EEG, EOG or OTHER, rejection rates, pre-stimulus noise and SME) and
%   TARGETSTEM + "_trials.csv" (one row per subject x bin x trial: that
%   trial's own pre-stimulus noise over the scalp channels, its z-score
%   within the subject, and whether it was rejected or flagged as a
%   baseline outlier).
%
%   A third, TARGETSTEM + "_sme.csv", carries one row per subject x
%   Measure window x bin x channel: the SME of that window's own score,
%   which estimator produced it, and the score itself (see erpScoreSME).
%   It is written even when no subject has a Measure result, as a
%   header-only file, so the report's own read_csv never has to be made
%   conditional on whether the file exists.
%
%   Three files rather than one because the three have genuinely different
%   grain: each plot in the report is a between-subject comparison of
%   summary rates (the first), a within-subject distribution across trials
%   (the second), or a per-window measurement error (the third), and
%   folding them together would repeat every coarser value once per finer
%   row.
%
%   Two more carry blinks by condition (dataQualityMetrics' blinkRows):
%   TARGETSTEM + "_blinks.csv", one row per subject x bin, how many of its
%   averaged trials hold a blink in the vertical EOG; and TARGETSTEM +
%   "_veog.csv", one row per subject x bin x sample, the bin's average
%   vertical EOG. Both are written header-only when no subject has one.
%
%   ENTRIES is a struct array with .subject/.group/.session/.quality, where
%   .quality is one dataQualityMetrics() return -- see
%   Alakazam.collectDataQualityEntries.
%
%   See also DATAQUALITYMETRICS, ERPSCORESME, GENERATEDATAQUALITYREPORT.
    summaryCsv    = [targetStem '_quality.csv'];
    trialCsv      = [targetStem '_trials.csv'];
    smeCsv        = [targetStem '_sme.csv'];
    provenanceCsv = [targetStem '_provenance.csv'];
    blinkCsv      = [targetStem '_blinks.csv'];
    veogCsv       = [targetStem '_veog.csv'];

    writeSummaryCsv(summaryCsv, entries);
    writeTrialCsv(trialCsv, entries);
    writeSmeCsv(smeCsv, entries);
    writeProvenanceCsv(provenanceCsv, entries);
    writeBlinkCsv(blinkCsv, entries);
    writeVeogCsv(veogCsv, entries);
end

% ----------------------------------------------------------------------- %
function writeBlinkCsv(file, entries)
%WRITEBLINKCSV  One row per subject x bin: the trials averaged, how many
%   could be assessed, and how many hold a blink.
    fid = openOrThrow(file);
    closeFile = onCleanup(@() fclose(fid));
    fprintf(fid, 'dataset,group,session,bin,source,corrected,n_trials,n_assessed,n_blinks,pct_blinks\n');
    for e = 1:numel(entries)
        entry = entries(e);
        if ~isfield(entry.quality, 'blinks')
            continue;
        end
        rows = entry.quality.blinks;
        for r = 1:numel(rows)
            fprintf(fid, '%s,%s,%s,%s,%s,%s,%s,%s,%s,%s\n', ...
                csvField(entry.subject), csvField(entry.group), csvField(entry.session), ...
                csvField(rows(r).bin), csvField(rows(r).source), csvField(rows(r).corrected), ...
                num(rows(r).n_trials), ...
                num(rows(r).n_assessed), num(rows(r).n_blinks), num(rows(r).pct_blinks));
        end
    end
end

function writeVeogCsv(file, entries)
%WRITEVEOGCSV  One row per subject x bin x sample: the bin's average
%   vertical EOG.
    fid = openOrThrow(file);
    closeFile = onCleanup(@() fclose(fid));
    fprintf(fid, 'dataset,group,session,bin,time_ms,veog_uv\n');
    for e = 1:numel(entries)
        entry = entries(e);
        if ~isfield(entry.quality, 'veog')
            continue;
        end
        rows = entry.quality.veog;
        prefix = sprintf('%s,%s,%s,', csvField(entry.subject), csvField(entry.group), ...
            csvField(entry.session));
        for r = 1:numel(rows)
            fprintf(fid, '%s%s,%s,%s\n', prefix, csvField(rows(r).bin), ...
                num(rows(r).time_ms), num(rows(r).veog_uv));
        end
    end
end

% ----------------------------------------------------------------------- %
function writeProvenanceCsv(file, entries)
%WRITEPROVENANCECSV  One row per subject x cleaning step x item: what each
%   step in that subject's branch actually did.
%
%   A fourth file for the same reason there are three: different grain. The
%   others are per bin/channel, per trial and per measurement window; this
%   one is per cleaning STEP, and the questions it answers ("which detector
%   is costing me trials", "how many components came out") are not asked of
%   any of those.
%
%   Written even when nothing has a provenance record, as a header-only
%   file, so the report's own read_csv never has to be conditional on the
%   file existing -- the same choice writeSmeCsv makes.
    fid = openOrThrow(file);
    closeFile = onCleanup(@() fclose(fid)); %#ok<NASGU>
    fprintf(fid, ['dataset,group,session,step,item,n,n_total,pct,n_unique,' ...
        'channel_epochs,channels_tested,scope,threshold,components,' ...
        'n_samples_rejected,n_samples,sensai,enova_epoch_max,enova_epoch_median,' ...
        'enova_channel_max,n_excluded,pct_within_one,mean_offset_ms,method,detail\n']);
    for e = 1:numel(entries)
        entry = entries(e);
        if ~isfield(entry.quality, 'provenance')
            continue;
        end
        rows = entry.quality.provenance;
        for r = 1:numel(rows)
            row = rows(r);
            fprintf(fid, '%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s\n', ...
                csvField(entry.subject), csvField(entry.group), csvField(entry.session), ...
                csvField(row.step), csvField(row.item), ...
                num(row.n), num(row.n_total), num(row.pct), num(row.n_unique), ...
                num(row.channel_epochs), num(row.channels_tested), csvField(row.scope), ...
                num(row.threshold), csvField(row.components), ...
                num(row.n_samples_rejected), num(row.n_samples), num(row.sensai), ...
                num(row.enova_epoch_max), num(row.enova_epoch_median), ...
                num(row.enova_channel_max), num(row.n_excluded), ...
                num(row.pct_within_one), num(row.mean_offset_ms), ...
                csvField(methodOf(row)), csvField(row.detail));
        end
    end
end

function m = methodOf(row)
%METHODOF  The row's method (AutoICA's ICA algorithm, which the report
%   cites), or '' for a row built before the column existed.
    m = '';
    if isfield(row, 'method')
        m = row.method;
    end
end

% ----------------------------------------------------------------------- %
function writeSummaryCsv(file, entries)
    fid = openOrThrow(file);
    closeFile = onCleanup(@() fclose(fid));
    fprintf(fid, ['dataset,group,session,bin,channel,channel_group,n_trials,n_trials_rejected,' ...
        'pct_trials_rejected,n_flagged,pct_flagged,n_interpolated,pct_interpolated,' ...
        'baseline_sd_uv,sme_uv,' ...
        'subject_pct_trials_rejected,subject_pct_channel_epochs_flagged,' ...
        'subject_pct_channel_epochs_interpolated,' ...
        'subject_pct_baseline_outlier_trials,subject_n_trials,subject_n_channels,' ...
        'subject_pct_trials_truncated,subject_max_truncated_pct,subject_rejection_ran,' ...
        'subject_n_trials_rejected,subject_n_trials_truncated,subject_n_trials_kept\n']);
    for e = 1:numel(entries)
        entry = entries(e);
        s = entry.quality.subject;
        rows = entry.quality.byBinChannel;
        for r = 1:numel(rows)
            fprintf(fid, '%s,%s,%s,%s,%s,%s,%d,%d,%s,%d,%s,%d,%s,%s,%s,%s,%s,%s,%s,%d,%d,%s,%s,%s,%d,%d,%d\n', ...
                csvField(entry.subject), csvField(entry.group), csvField(entry.session), ...
                csvField(rows(r).bin), csvField(rows(r).channel), csvField(rows(r).channel_group), ...
                rows(r).n_trials, rows(r).n_trials_rejected, num(rows(r).pct_trials_rejected), ...
                rows(r).n_flagged, num(rows(r).pct_flagged), ...
                rows(r).n_interpolated, num(rows(r).pct_interpolated), ...
                num(rows(r).baseline_sd_uv), num(rows(r).sme_uv), ...
                num(s.pct_trials_rejected), num(s.pct_channel_epochs_flagged), ...
                num(s.pct_channel_epochs_interpolated), ...
                num(s.pct_baseline_outlier_trials), s.n_trials, s.n_channels, ...
                num(s.pct_trials_truncated), num(s.max_truncated_pct_of_epoch), ...
                num(s.rejection_ran), ...
                s.n_trials_rejected, s.n_trials_truncated, ...
                s.n_trials - s.n_trials_rejected);
        end
    end
end

function writeTrialCsv(file, entries)
    fid = openOrThrow(file);
    closeFile = onCleanup(@() fclose(fid));
    fprintf(fid, 'dataset,group,session,bin,trial,baseline_sd_uv,baseline_z,rejected,baseline_outlier\n');
    for e = 1:numel(entries)
        entry = entries(e);
        rows = entry.quality.byTrial;
        for r = 1:numel(rows)
            fprintf(fid, '%s,%s,%s,%s,%d,%s,%s,%d,%d\n', ...
                csvField(entry.subject), csvField(entry.group), csvField(entry.session), ...
                csvField(rows(r).bin), rows(r).trial, ...
                num(rows(r).baseline_sd_uv), num(rows(r).baseline_z), ...
                rows(r).rejected, rows(r).baseline_outlier);
        end
    end
end

function writeSmeCsv(file, entries)
    fid = openOrThrow(file);
    closeFile = onCleanup(@() fclose(fid));
    fprintf(fid, 'dataset,group,session,window,bin,channel,measure,method,sme_uv,score\n');
    for e = 1:numel(entries)
        entry = entries(e);
        if ~isfield(entry.quality, 'byWindowChannel')
            continue;
        end
        rows = entry.quality.byWindowChannel;
        for r = 1:numel(rows)
            fprintf(fid, '%s,%s,%s,%s,%s,%s,%s,%s,%s,%s\n', ...
                csvField(entry.subject), csvField(entry.group), csvField(entry.session), ...
                csvField(rows(r).window), csvField(rows(r).bin), csvField(rows(r).channel), ...
                csvField(rows(r).measure), csvField(rows(r).method), ...
                num(rows(r).sme_uv), num(rows(r).score));
        end
    end
end

% ----------------------------------------------------------------------- %
function s = num(v)
%NUM  A numeric CSV field, written as an empty field (not the literal text
%   "NaN") when there is no value -- readr's own default na = c("", "NA")
%   then reads it back as a real NA rather than coercing the whole column
%   to character.
    if isempty(v) || ~isfinite(v)
        s = '';
    else
        s = sprintf('%.6g', v);
    end
end

function fid = openOrThrow(file)
    fid = fopen(file, 'w');
    if fid < 0
        throw(MException('Alakazam:exportDataQualityCSVs', ...
            'I''m afraid I could not open "%s" for writing.', file));
    end
end
