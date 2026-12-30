%% Description
% Identify temporal reporting overlaps in the gaseous radiocarbon
% emission inventory following all ER-based gap-filling procedures.
%
% Gaseous 14C emissions are reported at different temporal
% resolutions, including annual, quarterly, monthly, and weekly.
% Multiple reporting resolutions may represent the same emissions
% and therefore cannot be summed directly.
%
% The purpose of this analysis is to identify where temporal
% reconciliation is required before constructing the annual and
% daily organic radiocarbon emission inventories.
%
% Methodology:
%   1. Select emission records from 2010 onward for PWR, BWR,
%      VVER, and HWGCR reactors.
%
%   2. Identify reporting entities with multiple temporal
%      resolutions within the same calendar year.
%
%   3. Compare annual organic emissions against the sum of
%      subannual organic emissions for each reporting entity.
%
%   4. Examine the number of subannual records and the available
%      month and week identifiers.
%
%   5. Identify potential duplicate reporting periods.
%
%   6. Use the reactor crosswalk to identify overlaps involving
%      different reporting entities representing the same
%      individual reactor.
%
%   7. Save diagnostic tables for subsequent temporal
%      reconciliation and graphical validation.
%
% Input:
%   data/processed/gaseous_emissions_inorganic_only.mat
%   data/processed/reactor_matching_final.mat
%
% Output:
%   data/processed/temporal_overlaps.mat
%
%   temporalRecords   : Target emission records.
%   entityOverlap     : Overlaps within reporting entities.
%   reactorOverlap    : Potential overlaps at individual-reactor level.
%   annualComparison  : Annual versus subannual organic emissions.
%   overlapRecords    : Original records involved in entity overlaps.
%   crossEntityRecords: Original records involved in cross-entity
%                       overlaps.
%   duplicatePeriods  : Potential duplicate reporting periods.
%   resolutionSummary : Reporting resolution and period identifiers.
%
% Units:
%   Organic emissions : GBq per reporting period.
%   Annual emissions  : GBq per calendar year.
%   Relative difference : Percent.
%
% Assumptions and limitations:
%   Organic 14C emissions are used as a proxy for 14CH4 emissions.
%
%   Annual and subannual records may represent overlapping
%   emissions rather than independent emission quantities.
%
%   Agreement between annual and summed subannual emissions
%   does not independently establish complete temporal coverage.
%
%   Weekly, monthly, and quarterly period definitions must be
%   verified before temporal reconciliation.
%
%   Grouped reactor emissions are not allocated to individual
%   reactors in this script.
%
%   The reactor crosswalk is used only to identify overlaps.
%
%   No emission records are modified, removed, or reconciled.
%   No electricity-based emission factors are calculated.
%
% Dependencies:
%   patch_inorganic_only.m
%   match_reactors_manual.m

clc
clear
close all

%% Load processed data

project = currentProject;
rootDir = project.RootFolder;

processedDir = fullfile(rootDir, 'data', 'processed');

load(fullfile(processedDir, ...
    'gaseous_emissions_inorganic_only.mat'), 'emissions');

load(fullfile(processedDir, ...
    'reactor_matching_final.mat'), 'reactorMap');

%% Define audit parameters

startYear = 2010;

targetTypes = ["PWR"; "BWR"; "VVER"; "HWGCR"];

%% Select target emission records

idx = emissions.Year >= startYear ...
    & ismember(emissions.ReactorType, targetTypes);

temporalRecords = emissions(idx,:);

temporalRecords.OriginalRow = find(idx);

temporalRecords.ReportingID = ...
    temporalRecords.Country + "::" ...
    + temporalRecords.Reactor;

T = temporalRecords;

assert(all(isfinite(T.C14_org_GBq) ...
    & T.C14_org_GBq >= 0), ...
    'Missing or invalid organic emissions detected.');

%% Identify reporting resolutions

isAnnual = T.Resolution == "annual";

isQuarterly = T.Resolution == "quarterly";

isMonthly = T.Resolution == "monthly";

isWeekly = T.Resolution == "weekly";

isSubannual = isQuarterly | isMonthly | isWeekly;

assert(all(isAnnual | isSubannual), ...
    'Unrecognized reporting resolution detected.');

%% Summarize available reporting resolutions

[G, resolutionSummary] = findgroups(T(:, ...
    {'Country','ReactorType','Resolution'}));

resolutionSummary.N_records = splitapply( ...
    @numel, T.Year, G);

resolutionSummary.N_entities = splitapply( ...
    @(x) numel(unique(x)), T.ReportingID, G);

resolutionSummary.FirstYear = splitapply( ...
    @min, T.Year, G);

resolutionSummary.LastYear = splitapply( ...
    @max, T.Year, G);

% Inspect how months and weeks are represented in the
% original inventory. Do not assume quarterly records
% use a particular month-numbering convention.

resolutionSummary.MonthValues = splitapply( ...
    @(x) strjoin(string(unique(x)), ", "), T.Month, G);

resolutionSummary.WeekValues = splitapply( ...
    @(x) strjoin(string(unique(x)), ", "), T.Week, G);

fprintf('\nAvailable reporting resolutions:\n\n');

disp(resolutionSummary);

%% Identify potential duplicate reporting periods

% Construct a period identifier from the original temporal fields.
% Missing Month and Week values are retained in the identifier.

periodKey = T.ReportingID + "::" ...
    + T.ReactorType + "::" ...
    + string(T.Year) + "::" ...
    + T.Resolution + "::" ...
    + string(T.Month) + "::" ...
    + string(T.Week);

[G, uniquePeriodKey] = findgroups(periodKey);

periodCount = splitapply(@numel, T.Year, G);

duplicateKey = uniquePeriodKey(periodCount > 1);

idxDuplicate = ismember(periodKey, duplicateKey);

duplicatePeriods = T(idxDuplicate,:);

fprintf('\nPotential duplicate reporting periods:\n\n');

fprintf('Duplicate period identifiers : %d\n', ...
    numel(duplicateKey));

fprintf('Records involved             : %d\n', ...
    height(duplicatePeriods));

if ~isempty(duplicatePeriods)

    disp(duplicatePeriods(:, ...
        {'Country','Reactor','ReactorType','Year', ...
        'Resolution','Month','Week', ...
        'C14_org_GBq','SourceFile'}));

end

%% Group records by reporting entity and year

[G, entityYear] = findgroups(T(:, ...
    {'Country','Reactor','ReactorType', ...
    'ReportingID','Year'}));

entityYear.N_annual = splitapply(@sum, isAnnual, G);

entityYear.N_quarterly = splitapply(@sum, isQuarterly, G);

entityYear.N_monthly = splitapply(@sum, isMonthly, G);

entityYear.N_weekly = splitapply(@sum, isWeekly, G);

entityYear.N_subannual = splitapply(@sum, isSubannual, G);

entityYear.N_resolutions = splitapply( ...
    @(x) numel(unique(x)), T.Resolution, G);

%% Identify overlapping reporting entity-years

idxOverlap = entityYear.N_resolutions > 1;

entityOverlap = entityYear(idxOverlap,:);

entityOverlap.AnnualSubannualOverlap = ...
    entityOverlap.N_annual > 0 ...
    & entityOverlap.N_subannual > 0;

entityOverlap.MixedSubannualOverlap = ...
    (entityOverlap.N_quarterly > 0) ...
    + (entityOverlap.N_monthly > 0) ...
    + (entityOverlap.N_weekly > 0) > 1;

fprintf('\nReporting-entity-level overlaps:\n\n');

fprintf('Entity-years with multiple resolutions : %d\n', ...
    height(entityOverlap));

fprintf('Annual-subannual overlaps              : %d\n', ...
    sum(entityOverlap.AnnualSubannualOverlap));

fprintf('Mixed subannual resolution overlaps    : %d\n', ...
    sum(entityOverlap.MixedSubannualOverlap));

entityOverlapSummary = groupsummary(entityOverlap, ...
    {'Country','ReactorType'});

disp(entityOverlapSummary);

%% Extract original overlapping records

entityYearKey = T.ReportingID + "::" ...
    + T.ReactorType + "::" + string(T.Year);

overlapKey = entityOverlap.ReportingID + "::" ...
    + entityOverlap.ReactorType + "::" ...
    + string(entityOverlap.Year);

overlapRecords = T(ismember(entityYearKey, overlapKey),:);

%% Calculate annual and subannual organic emissions separately

% Assign NaN where a particular resolution is unavailable.
% This distinguishes missing records from zero emissions.

entityYear.Annual_org_GBq = splitapply( ...
    @sumAvailable, T.C14_org_GBq, isAnnual, G);

entityYear.Quarterly_org_GBq = splitapply( ...
    @sumAvailable, T.C14_org_GBq, isQuarterly, G);

entityYear.Monthly_org_GBq = splitapply( ...
    @sumAvailable, T.C14_org_GBq, isMonthly, G);

entityYear.Weekly_org_GBq = splitapply( ...
    @sumAvailable, T.C14_org_GBq, isWeekly, G);

%% Compare annual and subannual organic emissions

% Only compare entity-years containing exactly one annual
% record and one type of subannual reporting resolution.
%
% Do not combine multiple subannual resolutions because
% they may themselves overlap.

nSubannualTypes = ...
    (entityYear.N_quarterly > 0) ...
    + (entityYear.N_monthly > 0) ...
    + (entityYear.N_weekly > 0);

idx = entityYear.N_annual == 1 ...
    & nSubannualTypes == 1;

annualComparison = entityYear(idx,:);

n = height(annualComparison);

annualComparison.SubannualResolution = strings(n,1);

annualComparison.Subannual_org_GBq = nan(n,1);

%% Assign quarterly emissions

idx = annualComparison.N_quarterly > 0;

annualComparison.SubannualResolution(idx) = "quarterly";

annualComparison.Subannual_org_GBq(idx) = ...
    annualComparison.Quarterly_org_GBq(idx);

%% Assign monthly emissions

idx = annualComparison.N_monthly > 0;

annualComparison.SubannualResolution(idx) = "monthly";

annualComparison.Subannual_org_GBq(idx) = ...
    annualComparison.Monthly_org_GBq(idx);

%% Assign weekly emissions

idx = annualComparison.N_weekly > 0;

annualComparison.SubannualResolution(idx) = "weekly";

annualComparison.Subannual_org_GBq(idx) = ...
    annualComparison.Weekly_org_GBq(idx);

%% Calculate annual-subannual differences

annualComparison.Difference_GBq = ...
    annualComparison.Subannual_org_GBq ...
    - annualComparison.Annual_org_GBq;

annualComparison.RelativeDifference_pct = nan(n,1);

idx = annualComparison.Annual_org_GBq > 0;

annualComparison.RelativeDifference_pct(idx) = ...
    annualComparison.Difference_GBq(idx) ...
    ./ annualComparison.Annual_org_GBq(idx) .* 100;

%% Identify zero-emission cases

annualComparison.BothZero = ...
    annualComparison.Annual_org_GBq == 0 ...
    & annualComparison.Subannual_org_GBq == 0;

annualComparison.AnnualZero_SubannualPositive = ...
    annualComparison.Annual_org_GBq == 0 ...
    & annualComparison.Subannual_org_GBq > 0;

annualComparison.AnnualPositive_SubannualZero = ...
    annualComparison.Annual_org_GBq > 0 ...
    & annualComparison.Subannual_org_GBq == 0;

%% Flag nominal subannual record counts

% These flags describe record counts only. They do not prove
% that all reporting periods are unique or cover the full year.

annualComparison.NominalRecordCount = ...
    (annualComparison.SubannualResolution == "quarterly" ...
    & annualComparison.N_quarterly == 4) ...
    | (annualComparison.SubannualResolution == "monthly" ...
    & annualComparison.N_monthly == 12) ...
    | (annualComparison.SubannualResolution == "weekly" ...
    & ismember(annualComparison.N_weekly, [52 53]));

%% Summarize annual-subannual comparisons

[Gcomp, comparisonSummary] = findgroups( ...
    annualComparison(:, ...
    {'Country','ReactorType','SubannualResolution'}));

comparisonSummary.N_entity_years = splitapply( ...
    @numel, annualComparison.Year, Gcomp);

comparisonSummary.N_nominal_count = splitapply( ...
    @sum, annualComparison.NominalRecordCount, Gcomp);

comparisonSummary.Annual_org_GBq = splitapply( ...
    @sum, annualComparison.Annual_org_GBq, Gcomp);

comparisonSummary.Subannual_org_GBq = splitapply( ...
    @sum, annualComparison.Subannual_org_GBq, Gcomp);

comparisonSummary.Difference_GBq = ...
    comparisonSummary.Subannual_org_GBq ...
    - comparisonSummary.Annual_org_GBq;

comparisonSummary.RelativeDifference_pct = ...
    nan(height(comparisonSummary),1);

idx = comparisonSummary.Annual_org_GBq > 0;

comparisonSummary.RelativeDifference_pct(idx) = ...
    comparisonSummary.Difference_GBq(idx) ...
    ./ comparisonSummary.Annual_org_GBq(idx) .* 100;

fprintf('\nAnnual versus subannual organic emissions:\n\n');

disp(comparisonSummary);

%% Identify individual-reactor-level reporting overlaps

% Expand the reporting identifiers through the reactor crosswalk.
% Do not expand or allocate the emission quantities.

M = T(:, {'ReportingID','Year','Resolution','OriginalRow'});

map = unique(reactorMap(:, {'ReportingID','ReactorID'}));

assert(all(ismember(M.ReportingID, map.ReportingID)), ...
    'One or more reporting entities lack reactor mappings.');

M = innerjoin(M, map, 'Keys', 'ReportingID');

M.IsAnnual = M.Resolution == "annual";

M.IsSubannual = ismember(M.Resolution, ...
    ["quarterly"; "monthly"; "weekly"]);

%% Group by individual reactor and calendar year

[Gr, reactorYear] = findgroups(M(:, ...
    {'ReactorID','Year'}));

reactorYear.N_annual = splitapply( ...
    @sum, M.IsAnnual, Gr);

reactorYear.N_subannual = splitapply( ...
    @sum, M.IsSubannual, Gr);

reactorYear.N_resolutions = splitapply( ...
    @(x) numel(unique(x)), M.Resolution, Gr);

reactorYear.N_reporting_entities = splitapply( ...
    @(x) numel(unique(x)), M.ReportingID, Gr);

reactorYear.ReportingEntities = splitapply( ...
    @(x) strjoin(unique(x), " | "), M.ReportingID, Gr);

reactorYear.Resolutions = splitapply( ...
    @(x) strjoin(unique(x), " | "), M.Resolution, Gr);

%% Identify potential reactor-level overlaps

idx = reactorYear.N_resolutions > 1 ...
    | reactorYear.N_reporting_entities > 1;

reactorOverlap = reactorYear(idx,:);

reactorOverlap.Country = extractBefore( ...
    reactorOverlap.ReactorID, "::");

reactorOverlap.AnnualSubannualOverlap = ...
    reactorOverlap.N_annual > 0 ...
    & reactorOverlap.N_subannual > 0;

reactorOverlap.CrossEntityOverlap = ...
    reactorOverlap.N_reporting_entities > 1;

fprintf('\nIndividual-reactor-level overlaps:\n\n');

fprintf('Potential overlapping reactor-years : %d\n', ...
    height(reactorOverlap));

fprintf('Annual-subannual overlaps           : %d\n', ...
    sum(reactorOverlap.AnnualSubannualOverlap));

fprintf('Potential cross-entity overlaps     : %d\n', ...
    sum(reactorOverlap.CrossEntityOverlap));

reactorOverlapSummary = groupsummary(reactorOverlap, ...
    {'Country','AnnualSubannualOverlap', ...
    'CrossEntityOverlap'});

disp(reactorOverlapSummary);

%% Identify records involved in cross-entity overlaps

crossEntityOverlap = reactorOverlap( ...
    reactorOverlap.CrossEntityOverlap,:);

reactorYearKey = M.ReactorID + "::" + string(M.Year);

crossEntityKey = crossEntityOverlap.ReactorID + "::" ...
    + string(crossEntityOverlap.Year);

idx = ismember(reactorYearKey, crossEntityKey);

originalRows = unique(M.OriginalRow(idx));

crossEntityRecords = T( ...
    ismember(T.OriginalRow, originalRows),:);

%% Summarize cross-entity reporting configurations

crossEntitySummary = groupsummary(crossEntityOverlap, ...
    {'Country','ReportingEntities','Resolutions'});

fprintf('\nCross-entity reporting configurations:\n\n');

disp(crossEntitySummary);

%% Display overall audit summary

fprintf('\nTemporal reconciliation audit:\n\n');

fprintf('Total emission records               : %d\n', ...
    height(T));

fprintf('Annual records                       : %d\n', ...
    sum(isAnnual));

fprintf('Quarterly records                    : %d\n', ...
    sum(isQuarterly));

fprintf('Monthly records                      : %d\n', ...
    sum(isMonthly));

fprintf('Weekly records                       : %d\n', ...
    sum(isWeekly));

fprintf('Overlapping reporting entity-years   : %d\n', ...
    height(entityOverlap));

fprintf('Potential overlapping reactor-years  : %d\n', ...
    height(reactorOverlap));

fprintf('Potential cross-entity overlaps      : %d\n', ...
    height(crossEntityOverlap));

fprintf('Potential duplicate period records   : %d\n', ...
    height(duplicatePeriods));

%% Save diagnostic results

save(fullfile(processedDir, 'temporal_overlaps.mat'), ...
    'temporalRecords', ...
    'resolutionSummary', ...
    'entityYear', ...
    'entityOverlap', ...
    'entityOverlapSummary', ...
    'annualComparison', ...
    'comparisonSummary', ...
    'overlapRecords', ...
    'reactorOverlap', ...
    'reactorOverlapSummary', ...
    'crossEntityOverlap', ...
    'crossEntitySummary', ...
    'crossEntityRecords', ...
    'duplicatePeriods');

fprintf('\nTemporal overlap audit saved.\n');

%% Local function

function y = sumAvailable(x, idx)

    if any(idx)

        y = sum(x(idx));

    else

        y = NaN;

    end

end