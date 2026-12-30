%% Description
% Estimate missing organic and inorganic gaseous radiocarbon emissions
% using historical reactor-specific emission ratios (ER).
%
% This script represents the first stage of the sequential ER-based
% gap-filling procedure for the nuclear 14CH4 emission inventory.
%
% Scientific rationale:
%   Historical speciation measurements from the same reporting entity
%   provide the most direct available constraint on organic emissions
%   when only total gaseous 14C emissions are reported.
%
%   Reactor-specific historical ER is therefore prioritized over
%   country-specific and global reactor-type-specific ER.
%
%   Historical ER statistics are derived exclusively from annual
%   reporting records using equal weighting of valid reporting years.
%
%   The Slovenian organic/inorganic reversal implemented in
%   patch_slovenia_ER.m is retained in both the emission inventory
%   and historical ER statistics.
%
% Methodology:
%   1. Load the patched gaseous emissions inventory and patched
%      reactor-specific ER statistics.
%
%   2. Identify emission records from 2010 onward for PWR, BWR,
%      VVER, and HWGCR reactors with positive reported total
%      gaseous emissions but missing organic and inorganic emissions.
%
%   3. Match each eligible record to its historical ER statistics
%      using country, reporting entity, and reactor type.
%
%   4. Estimate organic and inorganic emissions using the historical
%      arithmetic mean ER of the same reporting entity:
%
%        C14_org_est   = C14_tot * ER_mean
%        C14_inorg_est = C14_tot * (1 - ER_mean)
%
%   5. Propagate the historical interannual standard deviation:
%
%        C14_org_est_SD = C14_tot * ER_std
%
%   6. Preserve reported total emissions and verify conservation
%      of total activity following speciation.
%
%   7. Record the estimation method, ER value, ER standard deviation,
%      and number of historical observations used for each estimate.
%
%   8. Save the updated emission inventory and a separate patch log.
%
% Input:
%   data/processed/gaseous_emissions_patched.mat
%   data/processed/reactor_ER_patched.mat
%
% Output:
%   data/processed/gaseous_emissions_historical_ER.mat
%
%   emissions :
%       Updated gaseous emission inventory.
%
%   historicalERPatchLog :
%       Original affected records, estimated emission components,
%       and historical ER statistics used for gap filling.
%
% Units:
%   Total, organic, and inorganic emissions : GBq per reporting period.
%   Estimated organic emission SD          : GBq per reporting period.
%   ER and ER standard deviation          : Dimensionless.
%
% Assumptions:
%   Organic 14C emissions are used as a proxy for 14CH4 emissions.
%
%   The historical mean ER is assumed to be representative of years
%   when the same reporting entity provides only total emissions.
%
%   Grouped reporting entities remain grouped. No individual reactor
%   speciation is inferred from grouped emission records.
%
%   USA historical ER statistics are retained for this stage.
%   Exclusion of USA data applies only to global ER calibration.
%
%   Historical ER statistics remain fixed throughout gap filling.
%   Estimated emission components are not used to recalibrate ER.
%
%   Although ER calibration uses annual records exclusively,
%   gap filling is applied to all available reporting resolutions.
%
%   Explicitly reported zero emissions are preserved.
%
%   Both estimated organic and inorganic emission components are
%   distinguished from reported values using ER_method.
%
% Limitations:
%   Historical ER variability may not adequately represent changes
%   in reactor operation, shutdown, or decommissioning.
%
%   A reporting entity with only one historical ER observation can
%   provide a mean ER but cannot constrain interannual variability.
%   Its estimated emission standard deviation is assigned NaN.
%
%   The propagated standard deviation accounts only for historical
%   ER variability. Uncertainty in reported total emissions is
%   not included.
%
%   Records with only one quantified emission component are not
%   modified by this script.
%
%   Records with explicitly reported zero total emissions are not
%   modified and can be handled separately without requiring ER.
%
%   Overlapping reporting periods are not reconciled in this script.
%   Temporal reconciliation will occur during construction of the
%   final daily emission inventory.
%
%   Records without historical reactor-specific ER remain unpatched
%   for subsequent country-specific and global ER gap filling.
%
%   No electricity-based emission factors are applied.
%
% Dependencies:
%   import_emissions.m
%   patch_slovenia_ER.m
%   audit_reactor_ER_patched.m

clc
clear
close all

%% Load processed data

project = currentProject;
rootDir = project.RootFolder;

processedDir = fullfile(rootDir, 'data', 'processed');

load(fullfile(processedDir, ...
    'gaseous_emissions_patched.mat'), 'emissions');

load(fullfile(processedDir, ...
    'reactor_ER_patched.mat'), 'reactorER');

%% Define patching parameters

startYear = 2010;

targetTypes = ["PWR"; "BWR"; "VVER"; "HWGCR"];

%% Preserve original emission inventory for validation

emissionsOriginal = emissions;

%% Identify records requiring ER-based gap filling

needsER = emissions.Year >= startYear ...
    & ismember(emissions.ReactorType, targetTypes) ...
    & isfinite(emissions.C14_tot_GBq) ...
    & emissions.C14_tot_GBq > 0 ...
    & isnan(emissions.C14_org_GBq) ...
    & isnan(emissions.C14_inorg_GBq);

%% Identify valid historical ER donors

validDonor = reactorER.N_validER > 0 ...
    & isfinite(reactorER.ER_mean) ...
    & reactorER.ER_mean >= 0 ...
    & reactorER.ER_mean <= 1 ...
    & ismember(reactorER.ReactorType, targetTypes);

donors = reactorER(validDonor,:);

%% Construct reporting entity identifiers

% Include reactor type in the identifier to prevent matching
% across different reactor technologies.

emissionKey = emissions.Country + "::" ...
    + emissions.Reactor + "::" ...
    + emissions.ReactorType;

donorKey = donors.Country + "::" ...
    + donors.Reactor + "::" ...
    + donors.ReactorType;

assert(numel(unique(donorKey)) == height(donors), ...
    'Duplicate historical ER donor identifiers detected.');

%% Match emission records to historical ER donors

[hasHistoricalER, donorIndex] = ...
    ismember(emissionKey, donorKey);

%% Identify records eligible for historical ER patching

idx = needsER & hasHistoricalER;

nPatched = sum(idx);

assert(nPatched > 0, ...
    'No eligible records found for historical ER patching.');

%% Extract historical ER statistics

matchedDonors = donors(donorIndex(idx),:);

ER_mean = matchedDonors.ER_mean;

ER_std = matchedDonors.ER_std;

N_validER = matchedDonors.N_validER;

%% Calculate organic and inorganic emissions

total = emissions.C14_tot_GBq(idx);

org_est = total .* ER_mean;

inorg_est = total .* (1 - ER_mean);

%% Propagate historical ER variability

org_est_SD = total .* ER_std;

%% Initialize emission estimation metadata

% These columns will also be used by subsequent country-specific
% and global ER patching scripts.

nRecords = height(emissions);

emissions.ER_method = repmat("not_applied", nRecords, 1);

emissions.ER_used = nan(nRecords,1);

emissions.ER_std_used = nan(nRecords,1);

emissions.ER_N_valid = nan(nRecords,1);

emissions.C14_org_est_SD_GBq = nan(nRecords,1);

%% Preserve original records in patch log

historicalERPatchLog = emissionsOriginal(idx,:);

historicalERPatchLog.OriginalRow = find(idx);

%% Apply historical reactor-specific ER patch

emissions.C14_org_GBq(idx) = org_est;

emissions.C14_inorg_GBq(idx) = inorg_est;

%% Record estimation metadata

emissions.ER_method(idx) = "historical_ER";

emissions.ER_used(idx) = ER_mean;

emissions.ER_std_used(idx) = ER_std;

emissions.ER_N_valid(idx) = N_validER;

emissions.C14_org_est_SD_GBq(idx) = org_est_SD;

%% Complete patch log

historicalERPatchLog.Estimated_org_GBq = org_est;

historicalERPatchLog.Estimated_inorg_GBq = inorg_est;

historicalERPatchLog.ER_used = ER_mean;

historicalERPatchLog.ER_std_used = ER_std;

historicalERPatchLog.ER_N_valid = N_validER;

historicalERPatchLog.C14_org_est_SD_GBq = org_est_SD;

historicalERPatchLog.ER_method = ...
    repmat("historical_ER", nPatched, 1);

%% Validate estimated emissions

assert(all(org_est >= 0), ...
    'Negative estimated organic emissions detected.');

assert(all(inorg_est >= 0), ...
    'Negative estimated inorganic emissions detected.');

%% Verify conservation of total emissions

totalAfter = emissions.C14_org_GBq(idx) ...
    + emissions.C14_inorg_GBq(idx);

tolerance = 10 .* eps(max(abs(total),1));

assert(all(abs(totalAfter - total) <= tolerance), ...
    'Estimated emission components do not conserve total activity.');

%% Verify reported total emissions remain unchanged

assert(isequaln(emissions.C14_tot_GBq, ...
    emissionsOriginal.C14_tot_GBq), ...
    'Reported total emissions were modified.');

%% Verify unpatched emission components remain unchanged

assert(isequaln(emissions.C14_org_GBq(~idx), ...
    emissionsOriginal.C14_org_GBq(~idx)), ...
    'Unpatched organic emissions were modified.');

assert(isequaln(emissions.C14_inorg_GBq(~idx), ...
    emissionsOriginal.C14_inorg_GBq(~idx)), ...
    'Unpatched inorganic emissions were modified.');

%% Identify remaining total-only emission records

remaining = needsER & ~idx;

%% Identify annual reporting records

annual = emissions.Resolution == "annual";

%% Display patch summary

fprintf('\nHistorical reactor-specific ER patch:\n\n');

fprintf('All reporting resolutions:\n');

fprintf('Records requiring ER before patch : %d\n', ...
    sum(needsER));

fprintf('Records patched                   : %d\n', ...
    sum(idx));

fprintf('Records remaining                 : %d\n', ...
    sum(remaining));

fprintf('Reporting entities patched        : %d\n', ...
    numel(unique(emissionKey(idx))));

fprintf('Patched records without ER SD     : %d\n', ...
    sum(isnan(ER_std)));

fprintf('\nAnnual reporting records only:\n');

fprintf('Records requiring ER before patch : %d\n', ...
    sum(needsER & annual));

fprintf('Records patched                   : %d\n', ...
    sum(idx & annual));

fprintf('Records remaining                 : %d\n', ...
    sum(remaining & annual));

fprintf('Reporting entities patched        : %d\n', ...
    numel(unique(emissionKey(idx & annual))));

%% Summarize patched records by reporting resolution

resolutionSummary = groupsummary( ...
    historicalERPatchLog, 'Resolution');

fprintf('\nPatched records by reporting resolution:\n\n');

disp(resolutionSummary);

%% Summarize annual patches by country and reactor type

annualPatchLog = historicalERPatchLog( ...
    historicalERPatchLog.Resolution == "annual",:);

[G, countrySummary] = findgroups(annualPatchLog(:, ...
    {'Country','ReactorType'}));

countrySummary.N_patched = splitapply( ...
    @numel, annualPatchLog.Year, G);

countrySummary.N_entities = splitapply( ...
    @(x) numel(unique(x)), annualPatchLog.Reactor, G);

countrySummary = sortrows(countrySummary, ...
    {'Country','ReactorType'});

fprintf('\nAnnual patches by country and reactor type:\n\n');

disp(countrySummary);

%% Save updated emission inventory

save(fullfile(processedDir, ...
    'gaseous_emissions_historical_ER.mat'), ...
    'emissions', 'historicalERPatchLog', ...
    'resolutionSummary', 'countrySummary');

fprintf('\nHistorical ER patched inventory saved.\n');