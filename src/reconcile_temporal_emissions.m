%% Description
% Reconcile overlapping temporal reporting resolutions in the gaseous
% radiocarbon emissions inventory.
%
% Where annual and subannual emissions represent the same emitted
% activity, retain the highest available temporal resolution and
% remove redundant annual records.
%
% The temporal overlap audit identified:
%
%   284 annual-subannual overlaps within reporting entities.
%    41 Swedish grouped annual records with complete individual
%       monthly reactor emissions.
%
% Annual and summed subannual organic emissions agree to numerical
% precision, except for negligible rounding differences in three
% French reactor-years.
%
% Methodology:
%   1. Load the temporal overlap audit results.
%
%   2. Verify temporal coverage and activity agreement for each
%      overlapping annual-subannual reporting entity-year.
%
%   3. Remove redundant annual records while retaining the original
%      subannual emissions without rescaling.
%
%   4. Reconcile Swedish grouped annual emissions against the
%      corresponding individual monthly reactor emissions.
%
%   5. Preserve annual records without higher-resolution emissions.
%
%   6. Verify that no overlapping reporting entities or temporal
%      resolutions remain at the individual reactor-year level.
%
%   7. Preserve excluded annual records and their corresponding
%      subannual replacement records in a reconciliation log.
%
%   8. Save the reconciled emission inventory.
%
% Input:
%   data/processed/temporal_overlaps.mat
%   data/processed/reactor_matching_final.mat
%
% Output:
%   data/processed/gaseous_emissions_reconciled.mat
%
%   emissions             : Reconciled target emission inventory.
%   reconciliationLog     : Annual-subannual activity comparisons
%                           and replacement record identifiers.
%   removedAnnualRecords  : Redundant annual emission records.
%   reconciliationSummary : Record counts by temporal resolution.
%
% Units:
%   Emissions           : GBq per reporting period.
%   Activity difference : GBq.
%
% Assumptions and limitations:
%   Organic 14C emissions are used as a proxy for 14CH4 emissions.
%
%   Higher-resolution emissions are prioritized where complete
%   reporting coverage exists.
%
%   A maximum absolute activity discrepancy of 0.002 GBq is
%   accepted to accommodate the rounding differences identified
%   during the temporal overlap audit.
%
%   Subannual emissions are not rescaled to match annual emissions.
%
%   Hungarian weekly records appear to follow ISO week numbering.
%   Exact weekly-to-daily allocation is handled separately.
%
%   Grouped emissions remain grouped unless individual reactor
%   emissions are already available, as in Sweden.
%
%   Organic emission activity is used for reconciliation because
%   organic 14C is the quantity of interest for this inventory.
%
%   No daily temporal allocation or electricity-based emission
%   factor estimation is performed.
%
%   The output contains only target reactor types from 2010 onward.
%   The complete preceding emission inventory remains unchanged.
%
% Dependencies:
%   patch_inorganic_only.m
%   audit_temporal_overlaps.m
%   match_reactors_manual.m

clc
clear
close all

%% Load processed data

project = currentProject;
rootDir = project.RootFolder;

processedDir = fullfile(rootDir, 'data', 'processed');

load(fullfile(processedDir, ...
    'temporal_overlaps.mat'), ...
    'temporalRecords', ...
    'annualComparison', ...
    'duplicatePeriods');

load(fullfile(processedDir, ...
    'reactor_matching_final.mat'), 'reactorMap');

T = temporalRecords;

%% Define reconciliation parameters

activityTolerance_GBq = 0.002;

nRecords = height(T);

remove = false(nRecords,1);

replacementUsed = false(nRecords,1);

reconciliationLog = table();

%% Validate input inventory

assert(isempty(duplicatePeriods), ...
    'Duplicate reporting periods must be resolved first.');

assert(all(isfinite(T.C14_org_GBq) ...
    & T.C14_org_GBq >= 0), ...
    'Missing or invalid organic emissions detected.');

%% Stage 1: Reconcile overlaps within reporting entities

for i = 1:height(annualComparison)

    %% Identify reporting entity and year

    C = annualComparison(i,:);

    entity = T.ReportingID == C.ReportingID ...
        & T.ReactorType == C.ReactorType ...
        & T.Year == C.Year;

    %% Identify annual and subannual records

    idxAnnual = find(entity ...
        & T.Resolution == "annual");

    idxSubannual = find(entity ...
        & T.Resolution == C.SubannualResolution);

    assert(numel(idxAnnual) == 1, ...
        'Expected exactly one annual emission record.');

    assert(~isempty(idxSubannual), ...
        'No subannual replacement records found.');

    %% Verify temporal coverage

    assert(checkCoverage(T(idxSubannual,:)), ...
        'Incomplete subannual coverage detected.');

    %% Compare annual and subannual activity

    annualOrg = T.C14_org_GBq(idxAnnual);

    subannualOrg = sum(T.C14_org_GBq(idxSubannual));

    difference = subannualOrg - annualOrg;

    assert(abs(difference) <= activityTolerance_GBq, ...
        'Annual-subannual activity discrepancy exceeds tolerance.');

    %% Ensure records have not already been reconciled

    assert(~remove(idxAnnual), ...
        'Annual record selected for removal more than once.');

    assert(~any(replacementUsed(idxSubannual)), ...
        'Subannual replacement records already used.');

    %% Mark redundant annual record

    remove(idxAnnual) = true;

    replacementUsed(idxSubannual) = true;

    %% Record reconciliation provenance

    row = makeLogRow(T, idxAnnual, idxSubannual, ...
        "same_reporting_entity");

    reconciliationLog = [reconciliationLog; row];

end

%% Stage 2: Reconcile Swedish grouped annual emissions

groupNames = [
    "Forsmark 1-3"
    "Oskarshamn 1-3"
    "Ringhals 2-4"
    ];

members = {
    ["Forsmark 1","Forsmark 2","Forsmark 3"]
    ["Oskarshamn 1","Oskarshamn 2","Oskarshamn 3"]
    ["Ringhals 2","Ringhals 3","Ringhals 4"]
    };

for i = 1:numel(groupNames)

    %% Identify grouped annual records

    annualRows = find( ...
        T.Country == "Sweden" ...
        & T.Reactor == groupNames(i) ...
        & T.Resolution == "annual");

    for j = 1:numel(annualRows)

        idxAnnual = annualRows(j);

        yr = T.Year(idxAnnual);

        %% Identify corresponding individual monthly emissions

        idxMonthly = find( ...
            T.Country == "Sweden" ...
            & ismember(T.Reactor, members{i}) ...
            & T.Year == yr ...
            & T.Resolution == "monthly");

        % Retain annual records where monthly data are unavailable.

        if isempty(idxMonthly)
            continue
        end

        %% Verify monthly coverage for each individual reactor

        for k = 1:numel(members{i})

            idxMember = idxMonthly( ...
                T.Reactor(idxMonthly) == members{i}(k));

            assert(checkCoverage(T(idxMember,:)), ...
                'Incomplete Swedish monthly reactor coverage.');

        end

        %% Compare grouped annual and individual monthly activity

        annualOrg = T.C14_org_GBq(idxAnnual);

        monthlyOrg = sum(T.C14_org_GBq(idxMonthly));

        difference = monthlyOrg - annualOrg;

        assert(abs(difference) <= activityTolerance_GBq, ...
            'Swedish grouped emission discrepancy exceeds tolerance.');

        %% Ensure records have not already been reconciled

        assert(~remove(idxAnnual), ...
            'Grouped annual record already selected for removal.');

        assert(~any(replacementUsed(idxMonthly)), ...
            'Monthly replacement records already used.');

        %% Mark redundant grouped annual record

        remove(idxAnnual) = true;

        replacementUsed(idxMonthly) = true;

        %% Record reconciliation provenance

        row = makeLogRow(T, idxAnnual, idxMonthly, ...
            "Swedish_grouped_annual");

        reconciliationLog = [reconciliationLog; row];

    end

end

%% Construct reconciled inventory

removedAnnualRecords = T(remove,:);

emissions = T(~remove,:);

%% Verify that only annual records were removed

assert(all(removedAnnualRecords.Resolution == "annual"), ...
    'Non-annual emission records were removed.');

assert(~any(remove & replacementUsed), ...
    'Subannual replacement records were removed.');

%% Verify preservation of all subannual emissions

originalSubannual = T(T.Resolution ~= "annual",:);

reconciledSubannual = emissions( ...
    emissions.Resolution ~= "annual",:);

assert(isequaln(originalSubannual, reconciledSubannual), ...
    'Subannual emission records were modified.');

%% Verify activity conservation

% Construct the annual-equivalent reference inventory by retaining
% redundant annual records but excluding their subannual replacements.
%
% Compare this reference with the reconciled inventory, which retains
% the subannual records instead of the redundant annual records.

referenceActivity_GBq = sum( ...
    T.C14_org_GBq(~replacementUsed));

reconciledActivity_GBq = sum(emissions.C14_org_GBq);

activityDifference_GBq = ...
    reconciledActivity_GBq - referenceActivity_GBq;

loggedDifference_GBq = ...
    sum(reconciliationLog.Difference_GBq);

assert(abs(activityDifference_GBq ...
    - loggedDifference_GBq) < 1e-8, ...
    'Inventory activity difference is inconsistent with the log.');

%% Verify absence of remaining reactor-level overlaps

% Expand reporting identifiers through the reactor crosswalk.
% This is a diagnostic expansion only. Emissions are not allocated
% or duplicated in the reconciled inventory.

M = emissions(:, ...
    {'ReportingID','Year','Resolution'});

map = unique(reactorMap(:, ...
    {'ReportingID','ReactorID'}));

assert(all(ismember(M.ReportingID, map.ReportingID)), ...
    'One or more emission records lack reactor mappings.');

M = innerjoin(M, map, 'Keys', 'ReportingID');

[G, reactorYear] = findgroups(M(:, ...
    {'ReactorID','Year'}));

reactorYear.N_resolutions = splitapply( ...
    @(x) numel(unique(x)), M.Resolution, G);

reactorYear.N_reporting_entities = splitapply( ...
    @(x) numel(unique(x)), M.ReportingID, G);

remainingOverlaps = reactorYear( ...
    reactorYear.N_resolutions > 1 ...
    | reactorYear.N_reporting_entities > 1,:);

assert(isempty(remainingOverlaps), ...
    'Overlapping reactor-years remain after reconciliation.');

%% Summarize record counts by reporting resolution

resolutions = [
    "annual"
    "quarterly"
    "monthly"
    "weekly"
    ];

reconciliationSummary = table(resolutions, ...
    'VariableNames', {'Resolution'});

n = height(reconciliationSummary);

reconciliationSummary.N_before = zeros(n,1);

reconciliationSummary.N_removed = zeros(n,1);

reconciliationSummary.N_after = zeros(n,1);

for i = 1:n

    r = resolutions(i);

    reconciliationSummary.N_before(i) = ...
        sum(T.Resolution == r);

    reconciliationSummary.N_removed(i) = ...
        sum(removedAnnualRecords.Resolution == r);

    reconciliationSummary.N_after(i) = ...
        sum(emissions.Resolution == r);

end

%% Summarize reconciliation by country and method

[G, countrySummary] = findgroups(reconciliationLog(:, ...
    {'Country','ReactorType','Method'}));

countrySummary.N_removed = splitapply( ...
    @numel, reconciliationLog.Year, G);

countrySummary.Annual_org_GBq = splitapply( ...
    @sum, reconciliationLog.Annual_org_GBq, G);

countrySummary.Replacement_org_GBq = splitapply( ...
    @sum, reconciliationLog.Replacement_org_GBq, G);

countrySummary.Difference_GBq = splitapply( ...
    @sum, reconciliationLog.Difference_GBq, G);

%% Display reconciliation summary

fprintf('\nTemporal reconciliation summary:\n\n');

fprintf('Original emission records       : %d\n', ...
    height(T));

fprintf('Same-entity annual records removed : %d\n', ...
    sum(reconciliationLog.Method == ...
    "same_reporting_entity"));

fprintf('Swedish grouped records removed : %d\n', ...
    sum(reconciliationLog.Method == ...
    "Swedish_grouped_annual"));

fprintf('Total annual records removed    : %d\n', ...
    sum(remove));

fprintf('Reconciled emission records     : %d\n', ...
    height(emissions));

fprintf('Remaining reactor-year overlaps : %d\n', ...
    height(remainingOverlaps));

fprintf('\nReporting resolution summary:\n\n');

disp(reconciliationSummary);

fprintf('\nReconciliation by country:\n\n');

disp(countrySummary);

%% Display activity conservation diagnostics

fprintf('\nActivity conservation:\n\n');

fprintf('Annual-equivalent reference : %.8f GBq\n', ...
    referenceActivity_GBq);

fprintf('Reconciled inventory        : %.8f GBq\n', ...
    reconciledActivity_GBq);

fprintf('Activity difference          : %.8f GBq\n', ...
    activityDifference_GBq);

fprintf('Maximum individual difference: %.8f GBq\n', ...
    max(abs(reconciliationLog.Difference_GBq)));

%% Save reconciled emission inventory

save(fullfile(processedDir, ...
    'gaseous_emissions_reconciled.mat'), ...
    'emissions', ...
    'reconciliationLog', ...
    'removedAnnualRecords', ...
    'reconciliationSummary', ...
    'countrySummary', ...
    'referenceActivity_GBq', ...
    'reconciledActivity_GBq', ...
    'activityDifference_GBq', ...
    'activityTolerance_GBq');

fprintf('\nReconciled emission inventory saved.\n');

%% Local function: Verify temporal coverage

function complete = checkCoverage(S)

    complete = false;

    if isempty(S)
        return
    end

    if numel(unique(S.Resolution)) ~= 1 ...
            || numel(unique(S.Year)) ~= 1
        return
    end

    resolution = S.Resolution(1);

    switch resolution

        case "quarterly"

            complete = isequal( ...
                sort(S.Month(:)), [3;6;9;12]);

        case "monthly"

            complete = isequal( ...
                sort(S.Month(:)), (1:12)');

        case "weekly"

            % Determine the expected number of ISO weeks.
            % This checks week numbering, not daily boundaries.

            yr = S.Year(1);

            jan4 = datetime(yr,1,4);

            nextJan4 = datetime(yr+1,1,4);

            firstMonday = jan4 ...
                - days(mod(weekday(jan4)-2,7));

            nextFirstMonday = nextJan4 ...
                - days(mod(weekday(nextJan4)-2,7));

            nWeeks = days(nextFirstMonday ...
                - firstMonday) / 7;

            complete = isequal( ...
                sort(S.Week(:)), (1:nWeeks)');

    end

end

%% Local function: Construct reconciliation log entry

function row = makeLogRow(T, idxAnnual, idxReplacement, method)

    annualOrg = T.C14_org_GBq(idxAnnual);

    replacementOrg = sum(T.C14_org_GBq(idxReplacement));

    difference = replacementOrg - annualOrg;

    row = table( ...
        T.Country(idxAnnual), ...
        T.Reactor(idxAnnual), ...
        T.ReactorType(idxAnnual), ...
        T.Year(idxAnnual), ...
        method, ...
        T.Resolution(idxReplacement(1)), ...
        numel(idxReplacement), ...
        annualOrg, ...
        replacementOrg, ...
        difference, ...
        T.OriginalRow(idxAnnual), ...
        {T.OriginalRow(idxReplacement)}, ...
        'VariableNames', { ...
        'Country', ...
        'Reactor', ...
        'ReactorType', ...
        'Year', ...
        'Method', ...
        'ReplacementResolution', ...
        'N_replacement', ...
        'Annual_org_GBq', ...
        'Replacement_org_GBq', ...
        'Difference_GBq', ...
        'AnnualOriginalRow', ...
        'ReplacementOriginalRows'});

end