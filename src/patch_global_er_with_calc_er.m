%% Description
% Estimate missing organic and inorganic gaseous radiocarbon emissions
% using calculated global reactor-type-specific emission ratios (ER).
%
% This script represents the third stage of the sequential ER-based
% gap-filling procedure and the baseline global ER scenario.
%
% Scientific rationale:
%   Where neither historical reactor-specific nor country-specific
%   ER is available, global reactor-type-specific ER provides the
%   remaining constraint on organic radiocarbon emissions.
%
%   Global ER statistics are derived from annual reporting records
%   from 2010 onward, excluding USA observations from calibration.
%
%   Each individual reactor receives equal statistical weight,
%   irrespective of the number of available reporting years.
%
%   The Slovenian organic/inorganic reversal is retained in the
%   global ER calibration.
%
% Methodology:
%   1. Load the emission inventory following historical and
%      country-specific ER patching.
%
%   2. Load the calculated global ER statistics for PWR, VVER,
%      and BWR reactors.
%
%   3. Identify remaining records with positive reported total
%      emissions but missing organic and inorganic emissions.
%
%   4. Match each record to the corresponding reactor-type ER.
%
%   5. Estimate organic and inorganic emissions:
%
%        C14_org_est   = C14_tot * ER_global
%        C14_inorg_est = C14_tot * (1 - ER_global)
%
%   6. Propagate total empirical ER variability:
%
%        C14_org_est_SD = C14_tot * ER_total_std
%
%   7. Preserve all reported emissions and previous ER estimates.
%
%   8. Verify conservation of total gaseous radiocarbon activity.
%
%   9. Save the completed global ER patch and associated metadata.
%
% Input:
%   data/processed/gaseous_emissions_country_ER.mat
%   data/processed/global_ER.mat
%
% Output:
%   data/processed/gaseous_emissions_global_calc_ER.mat
%
%   emissions            : Updated emission inventory.
%   historicalERPatchLog : Historical ER patch provenance.
%   countryERPatchLog    : Country-specific ER patch provenance.
%   globalERPatchLog     : Global ER patch provenance.
%   ER_parameters        : ER parameters used in this scenario.
%   resolutionSummary    : Patches by reporting resolution.
%   countrySummary       : Patches by country and reactor type.
%
% Units:
%   Emissions and emission SD : GBq per reporting period.
%   ER and ER SD              : Dimensionless.
%
% Assumptions:
%   Organic 14C emissions are used as a proxy for 14CH4 emissions.
%
%   Global reactor-type-specific ER is representative of reactors
%   without historical or country-specific speciation data.
%
%   Global ER statistics are fixed and are not recalibrated using
%   previously estimated emissions.
%
%   ER calibration is annual-only, whereas ER patching is applied
%   across all available reporting resolutions.
%
%   Explicitly reported zero emissions are preserved.
%
%   HWGCR does not require global ER patching.
%
% Limitations:
%   Global ER may not capture country-specific or reactor-specific
%   differences in emission speciation.
%
%   Propagated standard deviations represent empirical variability,
%   rather than uncertainty in the estimated global mean.
%
%   Uncertainty in reported total emissions is not included.
%
%   Records with only one quantified emission component are not
%   modified by this script.
%
%   Overlapping annual and subannual reporting periods are not
%   reconciled at this stage.
%
%   Mixed reactor types, including PWR-PHWR reporting groups,
%   remain outside the current gap-filling procedure.
%
%   No electricity-based emission factors are applied.
%
% Data preservation:
%   All preceding emission inventories and calibration datasets
%   remain unchanged.
%
% Dependencies:
%   patch_historical_ER.m
%   patch_country_ER.m
%   audit_global_ER.m

clc
clear
close all

%% Load processed data

project = currentProject;
rootDir = project.RootFolder;

processedDir = fullfile(rootDir, 'data', 'processed');

load(fullfile(processedDir, ...
    'gaseous_emissions_country_ER.mat'), ...
    'emissions', ...
    'historicalERPatchLog', ...
    'countryERPatchLog');

load(fullfile(processedDir, ...
    'global_ER.mat'), 'globalER');

%% Define scenario parameters

startYear = 2010;

targetTypes = ["PWR"; "VVER"; "BWR"];

scenario = "calculated_ER";

patchMethod = "global_calc_ER";

outputFile = "gaseous_emissions_global_calc_ER.mat";

%% Define global ER parameters

ER_parameters = globalER(:, ...
    {'ReactorType','ER_mean','ER_total_std','N_validER'});

ER_parameters.ER_mean_source = repmat( ...
    "Calculated global ER", height(ER_parameters),1);

ER_parameters.ER_SD_source = repmat( ...
    "Calculated empirical global ER SD", ...
    height(ER_parameters),1);

%% Preserve preceding inventory

emissionsOriginal = emissions;

%% Identify remaining records requiring ER

needsER = emissions.Year >= startYear ...
    & ismember(emissions.ReactorType, targetTypes) ...
    & isfinite(emissions.C14_tot_GBq) ...
    & emissions.C14_tot_GBq > 0 ...
    & isnan(emissions.C14_org_GBq) ...
    & isnan(emissions.C14_inorg_GBq) ...
    & emissions.ER_method == "not_applied";

%% Validate global ER parameters

assert(numel(unique(ER_parameters.ReactorType)) ...
    == height(ER_parameters), ...
    'Duplicate global ER parameters detected.');

assert(all(isfinite(ER_parameters.ER_mean) ...
    & ER_parameters.ER_mean >= 0 ...
    & ER_parameters.ER_mean <= 1), ...
    'Invalid global ER mean.');

assert(all(isfinite(ER_parameters.ER_total_std) ...
    & ER_parameters.ER_total_std >= 0), ...
    'Invalid global ER standard deviation.');

%% Match records to global reactor-type-specific ER

[hasGlobalER, donorIndex] = ismember( ...
    emissions.ReactorType, ...
    ER_parameters.ReactorType);

idx = needsER & hasGlobalER;

nPatched = sum(idx);

assert(nPatched > 0, ...
    'No eligible records found for global ER patching.');

assert(all(hasGlobalER(needsER)), ...
    'Some eligible records lack global ER parameters.');

%% Extract global ER parameters

matchedDonors = ER_parameters(donorIndex(idx),:);

ER_mean = matchedDonors.ER_mean;

ER_std = matchedDonors.ER_total_std;

N_validER = matchedDonors.N_validER;

%% Calculate organic and inorganic emissions

total = emissions.C14_tot_GBq(idx);

org_est = total .* ER_mean;

inorg_est = total .* (1 - ER_mean);

%% Propagate global ER variability

org_est_SD = total .* ER_std;

%% Preserve original records in patch log

globalERPatchLog = emissionsOriginal(idx,:);

globalERPatchLog.OriginalRow = find(idx);

%% Apply global ER patch

emissions.C14_org_GBq(idx) = org_est;

emissions.C14_inorg_GBq(idx) = inorg_est;

%% Record estimation metadata

emissions.ER_method(idx) = patchMethod;

emissions.ER_used(idx) = ER_mean;

emissions.ER_std_used(idx) = ER_std;

emissions.ER_N_valid(idx) = N_validER;

emissions.C14_org_est_SD_GBq(idx) = org_est_SD;

%% Complete global ER patch log

globalERPatchLog.Estimated_org_GBq = org_est;

globalERPatchLog.Estimated_inorg_GBq = inorg_est;

globalERPatchLog.ER_used = ER_mean;

globalERPatchLog.ER_std_used = ER_std;

globalERPatchLog.ER_N_valid = N_validER;

globalERPatchLog.C14_org_est_SD_GBq = org_est_SD;

globalERPatchLog.ER_method = ...
    repmat(patchMethod, nPatched,1);

globalERPatchLog.ER_mean_source = ...
    matchedDonors.ER_mean_source;

globalERPatchLog.ER_SD_source = ...
    matchedDonors.ER_SD_source;

%% Validate estimated emissions

assert(all(org_est >= 0 & inorg_est >= 0), ...
    'Negative estimated emissions detected.');

%% Verify conservation of total emissions

totalAfter = emissions.C14_org_GBq(idx) ...
    + emissions.C14_inorg_GBq(idx);

tolerance = 10 .* eps(max(abs(total),1));

assert(all(abs(totalAfter - total) <= tolerance), ...
    'Estimated components do not conserve total activity.');

%% Verify reported total emissions remain unchanged

assert(isequaln(emissions.C14_tot_GBq, ...
    emissionsOriginal.C14_tot_GBq), ...
    'Reported total emissions were modified.');

%% Verify previously reported and patched records remain unchanged

assert(isequaln(emissions(~idx,:), ...
    emissionsOriginal(~idx,:)), ...
    'Unpatched emission records were modified.');

%% Identify remaining positive total-only records

% Include HWGCR in the final check, although no HWGCR
% records are expected to require global ER.

remaining = emissions.Year >= startYear ...
    & ismember(emissions.ReactorType, ...
    ["PWR"; "VVER"; "BWR"; "HWGCR"]) ...
    & isfinite(emissions.C14_tot_GBq) ...
    & emissions.C14_tot_GBq > 0 ...
    & isnan(emissions.C14_org_GBq) ...
    & isnan(emissions.C14_inorg_GBq);

%% Identify annual records

annual = emissions.Resolution == "annual";

%% Construct reporting entity identifiers

reportingKey = emissions.Country + "::" ...
    + emissions.Reactor + "::" ...
    + emissions.ReactorType;

%% Display global ER patch summary

fprintf('\nGlobal ER patch: %s\n\n', scenario);

disp(ER_parameters);

fprintf('All reporting resolutions:\n');

fprintf('Records requiring ER before patch : %d\n', ...
    sum(needsER));

fprintf('Records patched                   : %d\n', ...
    sum(idx));

fprintf('Records remaining                 : %d\n', ...
    sum(remaining));

fprintf('Reporting entities patched        : %d\n', ...
    numel(unique(reportingKey(idx))));

fprintf('\nAnnual reporting records only:\n');

fprintf('Records patched                   : %d\n', ...
    sum(idx & annual));

fprintf('Records remaining                 : %d\n', ...
    sum(remaining & annual));

fprintf('Subannual records patched         : %d\n', ...
    sum(idx & ~annual));

%% Summarize patches by reporting resolution

resolutionSummary = groupsummary( ...
    globalERPatchLog, 'Resolution');

fprintf('\nPatched records by reporting resolution:\n\n');

disp(resolutionSummary);

%% Summarize patches by country, type and resolution

[G, countrySummary] = findgroups(globalERPatchLog(:, ...
    {'Country','ReactorType','Resolution'}));

countrySummary.N_patched = splitapply( ...
    @numel, globalERPatchLog.Year, G);

countrySummary.N_entities = splitapply( ...
    @(x) numel(unique(x)), globalERPatchLog.Reactor, G);

countrySummary.ER_used = splitapply( ...
    @mean, globalERPatchLog.ER_used, G);

countrySummary.ER_std_used = splitapply( ...
    @mean, globalERPatchLog.ER_std_used, G);

countrySummary = sortrows(countrySummary, ...
    {'Country','ReactorType','Resolution'});

fprintf('\nPatches by country, reactor type and resolution:\n\n');

disp(countrySummary);

%% Display cumulative ER patching summary

nHistorical = sum(emissions.ER_method == "historical_ER");

nCountry = sum(emissions.ER_method == "country_ER");

nGlobal = sum(emissions.ER_method == patchMethod);

fprintf('\nCumulative ER patching summary:\n\n');

fprintf('Historical ER records : %d\n', nHistorical);
fprintf('Country ER records    : %d\n', nCountry);
fprintf('Global ER records     : %d\n', nGlobal);

fprintf('Total patched records : %d\n', ...
    nHistorical + nCountry + nGlobal);

fprintf('Remaining records     : %d\n', sum(remaining));

%% Check remaining records

if any(remaining)

    warning('Some positive total-only records remain unpatched.');

    disp(emissions(remaining,:));

end

%% Save updated emission inventory

save(fullfile(processedDir, outputFile), ...
    'emissions', ...
    'historicalERPatchLog', ...
    'countryERPatchLog', ...
    'globalERPatchLog', ...
    'ER_parameters', ...
    'resolutionSummary', ...
    'countrySummary', ...
    'scenario');

fprintf('\nGlobal ER patched inventory saved:\n%s\n', ...
    outputFile);