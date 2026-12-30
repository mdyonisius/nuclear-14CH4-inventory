%% Description
% Estimate missing organic and inorganic gaseous radiocarbon emissions
% using country-specific and reactor-type-specific emission ratios (ER).
%
% This script represents the second stage of the sequential ER-based
% gap-filling procedure for the nuclear 14CH4 emission inventory.
%
% Scientific rationale:
%   Where historical reactor-specific ER is unavailable, emission
%   speciation from other reporting entities of the same reactor type
%   within the same country provides the next available constraint.
%
%   Country-specific ER may account for national differences in
%   reactor operation, emission treatment, regulatory requirements,
%   and emission reporting methodology.
%
%   Country-specific ER is therefore prioritized over global
%   reactor-type-specific ER, but not over historical ER.
%
% Methodology:
%   1. Load the gaseous emission inventory following historical
%      reactor-specific ER patching.
%
%   2. Load country-specific ER statistics calculated from the
%      patched annual emission inventory.
%
%   3. Identify remaining records from 2010 onward for PWR, BWR,
%      VVER, and HWGCR reactors with positive reported total
%      emissions but missing organic and inorganic emissions.
%
%   4. Match each eligible record to its country-specific ER
%      statistics using country and reactor type.
%
%   5. Estimate organic and inorganic emissions:
%
%        C14_org_est   = C14_tot * ER_country
%        C14_inorg_est = C14_tot * (1 - ER_country)
%
%   6. Propagate the total empirical country-specific ER standard
%      deviation, incorporating both within-reactor and
%      between-reactor variability:
%
%        C14_org_est_SD = C14_tot * ER_total_std
%
%   7. Preserve all reported emissions and previously estimated
%      emissions from historical ER patching.
%
%   8. Record the estimation method, ER value, ER standard
%      deviation, and number of donor observations.
%
%   9. Verify conservation of total gaseous 14C activity.
%
%  10. Save the updated emission inventory and patch log.
%
% Input:
%   data/processed/gaseous_emissions_historical_ER.mat
%   data/processed/local_ER_patched.mat
%
% Output:
%   data/processed/gaseous_emissions_country_ER.mat
%
%   emissions :
%       Updated gaseous emission inventory containing both
%       historical and country-specific ER estimates.
%
%   historicalERPatchLog :
%       Provenance of the preceding historical ER patch.
%
%   countryERPatchLog :
%       Original affected records, estimated emissions, and
%       country-specific ER statistics used for gap filling.
%
%   resolutionSummary :
%       Number of newly patched records by reporting resolution.
%
%   countrySummary :
%       Number of newly patched annual records by country
%       and reactor type.
%
% Units:
%   Total, organic, and inorganic emissions : GBq per reporting period.
%   Estimated organic emission SD          : GBq per reporting period.
%   ER and ER standard deviation          : Dimensionless.
%
% Assumptions:
%   Organic 14C emissions are used as a proxy for 14CH4 emissions.
%
%   Country-specific ER is assumed to be representative of reactors
%   of the same technology within the same country where historical
%   reactor-specific speciation is unavailable.
%
%   Country-specific ER statistics retain the equal reporting-entity
%   weighting established in audit_local_ER_patched.m.
%
%   The Slovenian organic/inorganic reversal is retained as a
%   methodological assumption.
%
%   USA data are retained for country-specific ER estimation.
%   Exclusion of USA data applies only to global ER calibration.
%
%   Country-specific ER statistics are derived exclusively from
%   annual reporting records. However, gap filling is applied
%   across all available temporal resolutions.
%
%   Country-specific ER statistics remain fixed throughout
%   the sequential gap-filling procedure.
%
%   Previously estimated emissions are not used as additional
%   calibration observations.
%
%   Explicitly reported zero emissions are preserved.
%
% Limitations:
%   Country-specific ER may not capture differences in emission
%   speciation among individual reactors of the same technology.
%
%   Prescribed emission ratios, particularly in the USA, may
%   underestimate actual physical emission variability.
%
%   The propagated standard deviation represents empirical ER
%   variability rather than uncertainty in the estimated mean.
%
%   Uncertainty in reported total emissions is not included.
%
%   Records with only one quantified emission component are not
%   modified by this script.
%
%   Explicitly reported zero total emissions are not modified.
%
%   Previously estimated historical ER uncertainties, including
%   missing uncertainties, remain unchanged.
%
%   Overlapping reporting periods are not reconciled in this script.
%   Temporal reconciliation will occur during construction of the
%   final daily emission inventory.
%
%   Records without country-specific ER remain unpatched for
%   subsequent global ER gap filling.
%
%   No global ER or electricity-based emission factors are applied.
%
% Dependencies:
%   import_emissions.m
%   patch_slovenia_ER.m
%   audit_reactor_ER_patched.m
%   audit_local_ER_patched.m
%   patch_historical_ER.m

clc
clear
close all

%% Load processed data

project = currentProject;
rootDir = project.RootFolder;

processedDir = fullfile(rootDir, 'data', 'processed');

load(fullfile(processedDir, ...
    'gaseous_emissions_historical_ER.mat'), ...
    'emissions', 'historicalERPatchLog');

load(fullfile(processedDir, ...
    'local_ER_patched.mat'), 'countryER');

%% Define patching parameters

startYear = 2010;

targetTypes = ["PWR"; "BWR"; "VVER"; "HWGCR"];

%% Preserve preceding emission inventory for validation

emissionsOriginal = emissions;

%% Identify remaining records requiring ER-based gap filling

needsER = emissions.Year >= startYear ...
    & ismember(emissions.ReactorType, targetTypes) ...
    & isfinite(emissions.C14_tot_GBq) ...
    & emissions.C14_tot_GBq > 0 ...
    & isnan(emissions.C14_org_GBq) ...
    & isnan(emissions.C14_inorg_GBq) ...
    & emissions.ER_method == "not_applied";

%% Identify valid country-specific ER donors

validDonor = countryER.N_validER > 0 ...
    & isfinite(countryER.ER_mean) ...
    & countryER.ER_mean >= 0 ...
    & countryER.ER_mean <= 1 ...
    & ismember(countryER.ReactorType, targetTypes);

donors = countryER(validDonor,:);

%% Construct country-reactor type identifiers

% Match country and reactor type simultaneously.
% For example, USA::PWR and USA::BWR are distinct donor groups.

emissionKey = emissions.Country + "::" ...
    + emissions.ReactorType;

donorKey = donors.Country + "::" ...
    + donors.ReactorType;

assert(numel(unique(donorKey)) == height(donors), ...
    'Duplicate country-specific ER donor identifiers detected.');

%% Match emission records to country-specific ER donors

[hasCountryER, donorIndex] = ...
    ismember(emissionKey, donorKey);

%% Identify records eligible for country-specific patching

idx = needsER & hasCountryER;

nPatched = sum(idx);

assert(nPatched > 0, ...
    'No eligible records found for country-specific ER patching.');

%% Extract country-specific ER statistics

matchedDonors = donors(donorIndex(idx),:);

ER_mean = matchedDonors.ER_mean;

ER_std = matchedDonors.ER_total_std;

N_validER = matchedDonors.N_validER;

N_entities = matchedDonors.N_entities;

%% Calculate organic and inorganic emissions

total = emissions.C14_tot_GBq(idx);

org_est = total .* ER_mean;

inorg_est = total .* (1 - ER_mean);

%% Propagate country-specific ER variability

org_est_SD = total .* ER_std;

%% Preserve original records in patch log

countryERPatchLog = emissionsOriginal(idx,:);

countryERPatchLog.OriginalRow = find(idx);

%% Apply country-specific ER patch

emissions.C14_org_GBq(idx) = org_est;

emissions.C14_inorg_GBq(idx) = inorg_est;

%% Record estimation metadata

% Preserve existing metadata columns established during
% historical reactor-specific ER patching.

emissions.ER_method(idx) = "country_ER";

emissions.ER_used(idx) = ER_mean;

emissions.ER_std_used(idx) = ER_std;

emissions.ER_N_valid(idx) = N_validER;

emissions.C14_org_est_SD_GBq(idx) = org_est_SD;

%% Complete patch log

countryERPatchLog.Estimated_org_GBq = org_est;

countryERPatchLog.Estimated_inorg_GBq = inorg_est;

countryERPatchLog.ER_used = ER_mean;

countryERPatchLog.ER_std_used = ER_std;

countryERPatchLog.ER_N_valid = N_validER;

countryERPatchLog.ER_N_entities = N_entities;

countryERPatchLog.ER_within_std = ...
    matchedDonors.ER_within_std;

countryERPatchLog.ER_between_std = ...
    matchedDonors.ER_between_std;

countryERPatchLog.C14_org_est_SD_GBq = org_est_SD;

countryERPatchLog.ER_method = ...
    repmat("country_ER", nPatched, 1);

%% Validate estimated emissions

assert(all(org_est >= 0), ...
    'Negative estimated organic emissions detected.');

assert(all(inorg_est >= 0), ...
    'Negative estimated inorganic emissions detected.');

assert(all(isnan(ER_std) | ...
    (isfinite(ER_std) & ER_std >= 0)), ...
    'Invalid country-specific ER standard deviation.');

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

%% Verify all unpatched records remain unchanged

% Includes original reported emissions, historical ER estimates,
% and their associated uncertainty and provenance information.

assert(isequaln(emissions(~idx,:), ...
    emissionsOriginal(~idx,:)), ...
    'Unpatched emission records were modified.');

%% Verify historical ER estimates remain unchanged

historical = emissionsOriginal.ER_method == "historical_ER";

assert(~any(idx & historical), ...
    'Historical ER records were selected for country ER patching.');

assert(isequaln(emissions(historical,:), ...
    emissionsOriginal(historical,:)), ...
    'Historical ER estimates were modified.');

%% Identify remaining total-only emission records

remaining = needsER & ~idx;

%% Identify annual reporting records

annual = emissions.Resolution == "annual";

%% Construct unique reporting entity identifiers

reportingKey = emissions.Country + "::" ...
    + emissions.Reactor + "::" ...
    + emissions.ReactorType;

%% Display patch summary

fprintf('\nCountry-specific ER patch:\n\n');

fprintf('All reporting resolutions:\n');

fprintf('Records requiring ER before patch : %d\n', ...
    sum(needsER));

fprintf('Records patched                   : %d\n', ...
    sum(idx));

fprintf('Records remaining                 : %d\n', ...
    sum(remaining));

fprintf('Reporting entities patched        : %d\n', ...
    numel(unique(reportingKey(idx))));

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
    numel(unique(reportingKey(idx & annual))));

%% Summarize patched records by reporting resolution

resolutionSummary = groupsummary( ...
    countryERPatchLog, 'Resolution');

fprintf('\nPatched records by reporting resolution:\n\n');

disp(resolutionSummary);

%% Summarize annual patches by country and reactor type

annualPatchLog = countryERPatchLog( ...
    countryERPatchLog.Resolution == "annual",:);

[G, countrySummary] = findgroups(annualPatchLog(:, ...
    {'Country','ReactorType'}));

countrySummary.N_patched = splitapply( ...
    @numel, annualPatchLog.Year, G);

countrySummary.N_entities = splitapply( ...
    @(x) numel(unique(x)), annualPatchLog.Reactor, G);

countrySummary.ER_used = splitapply( ...
    @mean, annualPatchLog.ER_used, G);

countrySummary.ER_std_used = splitapply( ...
    @mean, annualPatchLog.ER_std_used, G);

countrySummary = sortrows(countrySummary, ...
    {'Country','ReactorType'});

fprintf('\nAnnual patches by country and reactor type:\n\n');

disp(countrySummary);

%% Display cumulative ER patching summary

fprintf('\nCumulative ER patching summary:\n\n');

fprintf('Historical ER records : %d\n', ...
    sum(emissions.ER_method == "historical_ER"));

fprintf('Country ER records    : %d\n', ...
    sum(emissions.ER_method == "country_ER"));

fprintf('Total patched records : %d\n', ...
    sum(emissions.ER_method == "historical_ER" ...
    | emissions.ER_method == "country_ER"));

%% Save updated emission inventory

save(fullfile(processedDir, ...
    'gaseous_emissions_country_ER.mat'), ...
    'emissions', ...
    'historicalERPatchLog', ...
    'countryERPatchLog', ...
    'resolutionSummary', ...
    'countrySummary');

fprintf('\nCountry ER patched inventory saved.\n');