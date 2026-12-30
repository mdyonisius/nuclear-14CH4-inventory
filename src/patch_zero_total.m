%% Description
% Assign zero organic and inorganic gaseous radiocarbon emissions
% where total gaseous 14C emissions are explicitly reported as zero.
%
% Scientific rationale:
%   Where total gaseous radiocarbon emissions are explicitly reported
%   as zero, both organic and inorganic emission components must
%   also be zero, assuming non-negative emission components.
%
%   These records do not require empirical emission ratios (ER)
%   or electricity-based emission factors (EF).
%
%   This patch distinguishes explicitly reported zero total emissions
%   from missing emission data.
%
% Methodology:
%   1. Load the gaseous emission inventory following calculated
%      global ER patching.
%
%   2. Select records from 2010 onward for PWR, BWR, VVER,
%      and HWGCR reactors.
%
%   3. Identify records with explicitly reported zero total
%      emissions and missing organic and inorganic components.
%
%   4. Assign zero to both missing emission components.
%
%   5. Record the patch method and preserve the original records
%      in a separate patch log.
%
%   6. Verify conservation of total gaseous radiocarbon activity
%      and preservation of all other emission records.
%
%   7. Save the updated emission inventory separately.
%
% Input:
%   data/processed/gaseous_emissions_global_calc_ER.mat
%
% Output:
%   data/processed/gaseous_emissions_zero_total.mat
%
%   emissions            : Updated gaseous emission inventory.
%   historicalERPatchLog : Historical ER patch provenance.
%   countryERPatchLog    : Country-specific ER patch provenance.
%   globalERPatchLog     : Global ER patch provenance.
%   zeroTotalPatchLog    : Zero-total emission patch provenance.
%   ER_parameters       : Global ER parameters.
%   zeroTotalSummary    : Zero-total patches by country,
%                         reactor type, and reporting resolution.
%
% Units:
%   Emissions : GBq per reporting period.
%
% Assumptions:
%   Organic and inorganic emissions are non-negative.
%
%   Explicitly reported zero total emissions are accepted as
%   valid reported values.
%
%   Missing emission values (NaN) are not interpreted as zero.
%
%   No ER is required or assigned to these records because
%   ER is mathematically undefined when total emissions are zero.
%
%   The uncertainty contribution associated with ER-based
%   estimation is zero because no ER estimation is performed.
%
% Limitations:
%   Reported zero emissions may reflect measurement detection
%   limits or reporting conventions rather than an absolute
%   absence of physical emissions.
%
%   Measurement uncertainty in reported zero emissions is not
%   independently quantified by this script.
%
%   Swiss inorganic-only records remain unchanged.
%
%   No electricity-based emission factors are applied.
%   No overlapping reporting periods are reconciled.
%
% Dependencies:
%   patch_global_er_with_calc_er.m
%   audit_emissions_completeness.m

clc
clear
close all

%% Load processed data

project = currentProject;
rootDir = project.RootFolder;

processedDir = fullfile(rootDir, 'data', 'processed');

load(fullfile(processedDir, ...
    'gaseous_emissions_global_calc_ER.mat'));

%% Define patching parameters

startYear = 2010;

targetTypes = ["PWR"; "BWR"; "VVER"; "HWGCR"];

%% Preserve preceding emission inventory

emissionsOriginal = emissions;

%% Identify explicitly reported zero total emissions

idx = emissions.Year >= startYear ...
    & ismember(emissions.ReactorType, targetTypes) ...
    & emissions.C14_tot_GBq == 0 ...
    & isnan(emissions.C14_org_GBq) ...
    & isnan(emissions.C14_inorg_GBq) ...
    & emissions.ER_method == "not_applied";

nPatched = sum(idx);

assert(nPatched > 0, ...
    'No eligible zero-total emission records found.');

%% Preserve original records in patch log

zeroTotalPatchLog = emissionsOriginal(idx,:);

zeroTotalPatchLog.OriginalRow = find(idx);

%% Assign zero organic and inorganic emissions

emissions.C14_org_GBq(idx) = 0;

emissions.C14_inorg_GBq(idx) = 0;

%% Record patch metadata

emissions.ER_method(idx) = "zero_total";

% ER is undefined when both emission components are zero.

emissions.ER_used(idx) = NaN;

emissions.ER_std_used(idx) = NaN;

emissions.ER_N_valid(idx) = NaN;

% No uncertainty contribution from ER-based estimation.

emissions.C14_org_est_SD_GBq(idx) = 0;

%% Complete patch log

zeroTotalPatchLog.Estimated_org_GBq = zeros(nPatched,1);

zeroTotalPatchLog.Estimated_inorg_GBq = zeros(nPatched,1);

zeroTotalPatchLog.ER_method = ...
    repmat("zero_total", nPatched,1);

zeroTotalPatchLog.C14_org_est_SD_GBq = zeros(nPatched,1);

zeroTotalPatchLog.PatchReason = repmat( ...
    "Explicitly reported zero total emissions", ...
    nPatched,1);

%% Verify conservation of total emissions

totalAfter = emissions.C14_org_GBq(idx) ...
    + emissions.C14_inorg_GBq(idx);

assert(all(totalAfter == emissions.C14_tot_GBq(idx)), ...
    'Zero-total patch violates emission mass balance.');

%% Verify reported total emissions remain unchanged

assert(isequaln(emissions.C14_tot_GBq, ...
    emissionsOriginal.C14_tot_GBq), ...
    'Reported total emissions were modified.');

%% Verify all other records remain unchanged

assert(isequaln(emissions(~idx,:), ...
    emissionsOriginal(~idx,:)), ...
    'Unpatched emission records were modified.');

%% Summarize zero-total patches

[G, zeroTotalSummary] = findgroups( ...
    zeroTotalPatchLog(:, ...
    {'Country','ReactorType','Resolution'}));

zeroTotalSummary.N_patched = splitapply( ...
    @numel, zeroTotalPatchLog.Year, G);

zeroTotalSummary.N_entities = splitapply( ...
    @(x) numel(unique(x)), zeroTotalPatchLog.Reactor, G);

fprintf('\nZero-total emission patch:\n\n');

fprintf('Records patched : %d\n', nPatched);

disp(zeroTotalSummary);

%% Evaluate remaining organic emission gaps

target = emissions.Year >= startYear ...
    & ismember(emissions.ReactorType, targetTypes);

hasOrg = isfinite(emissions.C14_org_GBq) ...
    & emissions.C14_org_GBq >= 0;

missingBefore = target ...
    & isnan(emissionsOriginal.C14_org_GBq);

missingAfter = target & ~hasOrg;

fprintf('\nOrganic emission completeness:\n\n');

fprintf('Total target records          : %d\n', ...
    sum(target));

fprintf('Missing organic before patch  : %d\n', ...
    sum(missingBefore));

fprintf('Missing organic after patch   : %d\n', ...
    sum(missingAfter));

fprintf('Quantified organic emissions  : %d\n', ...
    sum(target & hasOrg));

fprintf('Organic emission coverage     : %.2f %%\n', ...
    100 * sum(target & hasOrg) / sum(target));

%% Summarize remaining missing organic emissions

remainingSummary = groupsummary( ...
    emissions(missingAfter,:), ...
    {'Country','ReactorType','Resolution'});

fprintf('\nRemaining records without organic emissions:\n\n');

disp(remainingSummary);

%% Display cumulative patching summary

fprintf('\nCumulative patching summary:\n\n');

fprintf('Historical ER records : %d\n', ...
    sum(emissions.ER_method == "historical_ER"));

fprintf('Country ER records    : %d\n', ...
    sum(emissions.ER_method == "country_ER"));

fprintf('Global ER records     : %d\n', ...
    sum(emissions.ER_method == "global_calc_ER"));

fprintf('Zero-total records    : %d\n', ...
    sum(emissions.ER_method == "zero_total"));

%% Save updated emission inventory

save(fullfile(processedDir, ...
    'gaseous_emissions_zero_total.mat'), ...
    'emissions', ...
    'historicalERPatchLog', ...
    'countryERPatchLog', ...
    'globalERPatchLog', ...
    'zeroTotalPatchLog', ...
    'ER_parameters', ...
    'resolutionSummary', ...
    'countrySummary', ...
    'zeroTotalSummary', ...
    'remainingSummary', ...
    'scenario');

fprintf('\nZero-total patched inventory saved.\n');