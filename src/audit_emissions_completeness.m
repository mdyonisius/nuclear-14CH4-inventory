%% Description
% Audit the completeness of the gaseous radiocarbon emissions
% inventory following sequential historical, country-specific,
% and calculated global ER gap filling.
%
% Scientific rationale:
%   Completion of ER-based gap filling does not necessarily imply
%   that organic radiocarbon emissions are quantified for every
%   reporting record.
%
%   Additional gaps may arise from explicitly reported zero total
%   emissions, partially speciated emissions, or the absence of
%   quantified gaseous emission data.
%
%   These cases must be identified before electricity-based
%   emission factors (EF) are calibrated and applied.
%
% Methodology:
%   1. Load the emission inventory following calculated global
%      ER patching.
%
%   2. Select records from 2010 onward for PWR, BWR, VVER,
%      and HWGCR reactors.
%
%   3. Classify records according to the availability of total,
%      organic, and inorganic gaseous radiocarbon emissions.
%
%   4. Identify records that could be resolved through direct
%      mass balance rather than ER or EF estimation.
%
%   5. Identify records without quantified organic emissions.
%
%   6. Identify negative, nonfinite, or potentially inconsistent
%      emission values requiring additional review.
%
%   7. Identify overlapping annual and subannual reporting
%      records at the original reporting-entity level.
%
%   8. Use the established reactor crosswalk to identify potential
%      overlaps involving different reporting entities that
%      represent the same individual reactor.
%
%   9. Save diagnostic tables without modifying the emissions.
%
% Input:
%   data/processed/gaseous_emissions_global_calc_ER.mat
%   data/processed/reactor_matching_final.mat
%
% Output:
%   data/processed/emissions_completeness.mat
%
%   auditRecords       : Emission records and completeness flags.
%   coverageSummary    : Data availability by reporting resolution.
%   missingOrgSummary  : Records without quantified organic emissions.
%   entityOverlap      : Annual/subannual reporting-entity overlaps.
%   reactorOverlap     : Annual/subannual individual-reactor overlaps.
%
% Units:
%   Emissions : GBq per reporting period.
%
% Assumptions:
%   Organic 14C emissions are used as a proxy for 14CH4 emissions.
%
%   NaN represents missing emission data and is not interpreted
%   as zero.
%
%   Explicitly reported zero emissions are valid observations.
%
%   Where reported total emissions and one emission component
%   are available, the missing component may potentially be
%   constrained by mass balance.
%
%   Grouped reactor records remain grouped. The reactor crosswalk
%   is used only to identify potential reporting overlaps.
%
% Limitations:
%   Annual and subannual overlaps are identified at the calendar
%   year level. This script does not determine whether subannual
%   records provide complete coverage of the corresponding year.
%
%   Reporting record counts do not represent independent emission
%   quantities because reporting periods may overlap.
%
%   Missing records that are entirely absent from the gaseous
%   emission inventory cannot be identified here. These will be
%   identified later using the electricity production inventory.
%
%   Mixed reactor types, including the PWR-PHWR Qinshan reporting
%   group, remain outside the current audit scope.
%
%   No emission values are modified or estimated.
%   No overlapping emissions are removed or reconciled.
%   No electricity-based emission factors are calculated.
%
% Dependencies:
%   patch_global_er_with_calc_er.m
%   match_reactors_manual.m

clc
clear
close all

%% Load processed data

project = currentProject;
rootDir = project.RootFolder;

processedDir = fullfile(rootDir, 'data', 'processed');

load(fullfile(processedDir, ...
    'gaseous_emissions_global_calc_ER.mat'), 'emissions');

load(fullfile(processedDir, ...
    'reactor_matching_final.mat'), 'reactorMap');

%% Define audit parameters

startYear = 2010;

targetTypes = ["PWR"; "BWR"; "VVER"; "HWGCR"];

%% Select target emission records

idx = emissions.Year >= startYear ...
    & ismember(emissions.ReactorType, targetTypes);

auditRecords = emissions(idx,:);

auditRecords.OriginalRow = find(idx);

auditRecords.ReportingID = auditRecords.Country ...
    + "::" + auditRecords.Reactor;

n = height(auditRecords);

%% Extract emission components

total = auditRecords.C14_tot_GBq;

org = auditRecords.C14_org_GBq;

inorg = auditRecords.C14_inorg_GBq;

%% Identify quantified emission components

auditRecords.HasTotal = isfinite(total) & total >= 0;

auditRecords.HasOrganic = isfinite(org) & org >= 0;

auditRecords.HasInorganic = isfinite(inorg) & inorg >= 0;

hasTotal = auditRecords.HasTotal;

hasOrg = auditRecords.HasOrganic;

hasInorg = auditRecords.HasInorganic;

%% Identify invalid emission values

% NaN is permitted because it represents missing data.

invalid = isinf(total) | isinf(org) | isinf(inorg) ...
    | total < 0 | org < 0 | inorg < 0;

auditRecords.InvalidEmission = invalid;

valid = ~invalid;

%% Classify emission completeness

auditRecords.Status = repmat("unclassified", n, 1);

% Both emission components quantified

idx = valid & hasOrg & hasInorg;

auditRecords.Status(idx) = "both_components_quantified";

% Zero total emissions, both components missing

idx = valid & hasTotal & total == 0 ...
    & ~hasOrg & ~hasInorg;

auditRecords.Status(idx) = "zero_total_only";

% Positive total emissions, both components missing

idx = valid & hasTotal & total > 0 ...
    & ~hasOrg & ~hasInorg;

auditRecords.Status(idx) = "positive_total_only";

% Organic emissions missing, total and inorganic available

idx = valid & hasTotal & ~hasOrg & hasInorg;

auditRecords.Status(idx) = "organic_missing_total_available";

% Inorganic emissions missing, total and organic available

idx = valid & hasTotal & hasOrg & ~hasInorg;

auditRecords.Status(idx) = "inorganic_missing_total_available";

% Organic emissions missing, no total available

idx = valid & ~hasTotal & ~hasOrg & hasInorg;

auditRecords.Status(idx) = "inorganic_only";

% Inorganic emissions missing, no total available

idx = valid & ~hasTotal & hasOrg & ~hasInorg;

auditRecords.Status(idx) = "organic_only";

% All emission components missing

idx = valid & ~hasTotal & ~hasOrg & ~hasInorg;

auditRecords.Status(idx) = "all_emissions_missing";

% Invalid emission values

auditRecords.Status(invalid) = "invalid_emission";

assert(~any(auditRecords.Status == "unclassified"), ...
    'Some emission records were not classified.');

%% Identify potential direct mass-balance patches

% Organic emissions could be calculated by subtraction only
% where the reported inorganic component does not exceed total.

auditRecords.CanCalculateOrganic = valid ...
    & hasTotal & hasInorg & ~hasOrg ...
    & total >= inorg;

auditRecords.CanCalculateInorganic = valid ...
    & hasTotal & hasOrg & ~hasInorg ...
    & total >= org;

%% Identify potential mass-balance inconsistencies

% These are diagnostic flags only.
% Small discrepancies may arise from reporting precision.

auditRecords.ComponentExceedsTotal = valid ...
    & hasTotal ...
    & ((hasOrg & org > total) ...
    | (hasInorg & inorg > total));

auditRecords.ZeroTotalConflict = valid ...
    & hasTotal & total == 0 ...
    & ((hasOrg & org > 0) ...
    | (hasInorg & inorg > 0));

%% Identify reporting resolutions

annual = auditRecords.Resolution == "annual";

subannual = ismember(auditRecords.Resolution, ...
    ["weekly"; "monthly"; "quarterly"]);

otherResolution = ~annual & ~subannual;

%% Summarize overall emission completeness

fprintf('\nGaseous emission completeness audit:\n\n');

fprintf('Total target records               : %d\n', n);

fprintf('Annual records                     : %d\n', ...
    sum(annual));

fprintf('Subannual records                  : %d\n', ...
    sum(subannual));

fprintf('Other reporting resolutions        : %d\n', ...
    sum(otherResolution));

fprintf('Quantified organic emissions       : %d\n', ...
    sum(hasOrg));

fprintf('Missing or invalid organic         : %d\n', ...
    sum(~hasOrg));

fprintf('Organic emission coverage          : %.2f %%\n', ...
    100 * sum(hasOrg) / n);

%% Summarize emission availability

coverageSummary = groupsummary(auditRecords, ...
    {'Status','Resolution'});

fprintf('\nCompleteness by reporting resolution:\n\n');

disp(coverageSummary);

%% Display annual emission completeness

annualSummary = groupsummary( ...
    auditRecords(annual,:), 'Status');

fprintf('\nAnnual emission completeness:\n\n');

disp(annualSummary);

%% Display potential direct mass-balance patches

fprintf('\nPotential direct patches:\n\n');

fprintf('Zero total, both components missing : %d\n', ...
    sum(auditRecords.Status == "zero_total_only"));

fprintf('Organic by subtraction              : %d\n', ...
    sum(auditRecords.CanCalculateOrganic));

fprintf('Inorganic by subtraction            : %d\n', ...
    sum(auditRecords.CanCalculateInorganic));

fprintf('Positive total-only records         : %d\n', ...
    sum(auditRecords.Status == "positive_total_only"));

fprintf('All emission components missing     : %d\n', ...
    sum(auditRecords.Status == "all_emissions_missing"));

%% Display potential inconsistencies

fprintf('\nPotential emission inconsistencies:\n\n');

fprintf('Invalid emission records            : %d\n', ...
    sum(auditRecords.InvalidEmission));

fprintf('Component exceeds reported total    : %d\n', ...
    sum(auditRecords.ComponentExceedsTotal));

fprintf('Zero total with positive component  : %d\n', ...
    sum(auditRecords.ZeroTotalConflict));

%% Summarize records without organic emissions

missingOrg = auditRecords(~hasOrg,:);

missingOrgSummary = groupsummary(missingOrg, ...
    {'Country','ReactorType','Resolution','Status'});

fprintf('\nRecords without quantified organic emissions:\n\n');

disp(missingOrgSummary);

%% Identify reporting-entity-level temporal overlaps

[G, entityOverlap] = findgroups(auditRecords(:, ...
    {'Country','Reactor','ReactorType','Year'}));

entityOverlap.N_annual = splitapply( ...
    @sum, annual, G);

entityOverlap.N_subannual = splitapply( ...
    @sum, subannual, G);

entityOverlap.N_annual_org = splitapply( ...
    @sum, annual & hasOrg, G);

entityOverlap.N_subannual_org = splitapply( ...
    @sum, subannual & hasOrg, G);

% Retain entity-years containing both reporting resolutions.

idx = entityOverlap.N_annual > 0 ...
    & entityOverlap.N_subannual > 0;

entityOverlap = entityOverlap(idx,:);

fprintf('\nReporting-entity-level overlaps:\n\n');

fprintf('Overlapping entity-years            : %d\n', ...
    height(entityOverlap));

fprintf('Overlaps with quantified organic    : %d\n', ...
    sum(entityOverlap.N_annual_org > 0 ...
    & entityOverlap.N_subannual_org > 0));

disp(groupsummary(entityOverlap, ...
    {'Country','ReactorType'}));

%% Identify individual-reactor-level overlaps

% Expand reporting entities through the reactor crosswalk.
% This expansion is for diagnostics only.
% Emission quantities are neither copied nor summed.

T = auditRecords(:, ...
    {'ReportingID','Year','Resolution', ...
    'OriginalRow','HasOrganic'});

map = unique(reactorMap(:, ...
    {'ReportingID','ReactorID'}));

%% Check reactor mapping coverage

mapped = ismember(T.ReportingID, map.ReportingID);

fprintf('\nReactor crosswalk coverage:\n\n');

fprintf('Mapped emission records             : %d\n', ...
    sum(mapped));

fprintf('Unmapped emission records           : %d\n', ...
    sum(~mapped));

%% Expand reporting records to individual reactor identifiers

M = innerjoin(T, map, 'Keys', 'ReportingID');

M.IsAnnual = M.Resolution == "annual";

M.IsSubannual = ismember(M.Resolution, ...
    ["weekly"; "monthly"; "quarterly"]);

%% Group by individual reactor and calendar year

[G, reactorOverlap] = findgroups(M(:, ...
    {'ReactorID','Year'}));

reactorOverlap.N_annual = splitapply( ...
    @sum, M.IsAnnual, G);

reactorOverlap.N_subannual = splitapply( ...
    @sum, M.IsSubannual, G);

reactorOverlap.N_annual_org = splitapply( ...
    @sum, M.IsAnnual & M.HasOrganic, G);

reactorOverlap.N_subannual_org = splitapply( ...
    @sum, M.IsSubannual & M.HasOrganic, G);

reactorOverlap.N_reporting_entities = splitapply( ...
    @(x) numel(unique(x)), M.ReportingID, G);

%% Retain overlapping individual reactor-years

idx = reactorOverlap.N_annual > 0 ...
    & reactorOverlap.N_subannual > 0;

reactorOverlap = reactorOverlap(idx,:);

%% Identify overlaps involving different reporting entities

reactorOverlap.CrossEntityOverlap = ...
    reactorOverlap.N_reporting_entities > 1;

reactorOverlap.Country = extractBefore( ...
    reactorOverlap.ReactorID, "::");

fprintf('\nIndividual-reactor-level overlaps:\n\n');

fprintf('Overlapping reactor-years           : %d\n', ...
    height(reactorOverlap));

fprintf('Overlaps with quantified organic    : %d\n', ...
    sum(reactorOverlap.N_annual_org > 0 ...
    & reactorOverlap.N_subannual_org > 0));

fprintf('Overlaps across reporting entities  : %d\n', ...
    sum(reactorOverlap.CrossEntityOverlap));

disp(groupsummary(reactorOverlap, ...
    {'Country','CrossEntityOverlap'}));

%% Save diagnostic results

save(fullfile(processedDir, ...
    'emissions_completeness.mat'), ...
    'auditRecords', ...
    'coverageSummary', ...
    'annualSummary', ...
    'missingOrgSummary', ...
    'entityOverlap', ...
    'reactorOverlap');

fprintf('\nEmission completeness audit saved.\n');