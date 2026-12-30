%% Description
% Estimate missing organic radiocarbon emissions from Swiss nuclear
% power plants (NPPs) that report only inorganic 14C emissions.
%
% Swiss NPPs initially report only inorganic 14C emissions in the
% compiled inventory. Goesgen reports both organic and inorganic
% emissions from 2018 onward, whereas Beznau, Leibstadt, and
% Muehleberg continue to have only inorganic emissions available.
%
% The missing organic emissions are estimated by rearranging
% the definition of the organic emission ratio (ER):
%
%   ER = C14_org / (C14_org + C14_inorg)
%
%   C14_org = C14_inorg * ER / (1 - ER)
%
% Methodology:
%   1. Identify Swiss emission records from 2010 onward with
%      quantified inorganic emissions but missing organic
%      and total gaseous emissions.
%
%   2. Assign ER using the established sequential hierarchy:
%
%        Goesgen    : Historical reactor-specific PWR ER.
%        Beznau     : Country-specific Swiss PWR ER.
%        Leibstadt  : Calculated global BWR ER.
%        Muehleberg : Calculated global BWR ER.
%
%   3. Estimate organic emissions from reported inorganic emissions.
%
%   4. Propagate ER variability using first-order error propagation:
%
%        C14_org_est_SD = C14_inorg * ER_std / (1 - ER)^2
%
%   5. Apply the patch to both annual and subannual records.
%
%   6. Preserve reported inorganic emissions, existing organic
%      emissions, and all preceding emission patches.
%
%   7. Save the updated inventory and associated patch log.
%
% Input:
%   data/processed/gaseous_emissions_zero_total.mat
%   data/processed/reactor_ER_patched.mat
%   data/processed/local_ER_patched.mat
%   data/processed/global_ER.mat
%
% Output:
%   data/processed/gaseous_emissions_inorganic_only.mat
%
%   emissions               : Updated gaseous emission inventory.
%   inorganicOnlyPatchLog   : Estimated organic emissions and
%                             associated ER provenance.
%   inorganicOnlySummary    : Summary of patched records.
%
%   All preceding patch logs and metadata are retained.
%
% Units:
%   Emissions and emission SD : GBq per reporting period.
%   ER and ER SD              : Dimensionless.
%
% Assumptions and limitations:
%   Organic 14C emissions are used as a proxy for 14CH4 emissions.
%
%   Reported inorganic emissions are assumed to represent the
%   inorganic component rather than total gaseous emissions.
%
%   Previously calibrated ER statistics are used without modification.
%
%   The Swiss country-specific PWR ER is derived solely from
%   Goesgen observations from 2018 onward.
%
%   The nonlinear relationship between organic emissions and ER
%   amplifies uncertainty as ER approaches unity.
%
%   Uncertainty in reported inorganic emissions is not included.
%
%   Reconstructed total emissions are retained in the patch log
%   without modifying the original reported total emission column.
%
%   No electricity-based emission factors are applied.
%   No overlapping reporting periods are reconciled.
%
% Dependencies:
%   patch_zero_total.m
%   audit_reactor_ER_patched.m
%   audit_local_ER_patched.m
%   audit_global_ER.m

clc
clear
close all

%% Load processed data

project = currentProject;
rootDir = project.RootFolder;

processedDir = fullfile(rootDir, 'data', 'processed');

% Load the complete preceding inventory into a structure
% to preserve all previous patch logs and scenario metadata.

inventory = load(fullfile(processedDir, ...
    'gaseous_emissions_zero_total.mat'));

emissions = inventory.emissions;

load(fullfile(processedDir, ...
    'reactor_ER_patched.mat'), 'reactorER');

load(fullfile(processedDir, ...
    'local_ER_patched.mat'), 'countryER');

load(fullfile(processedDir, ...
    'global_ER.mat'), 'globalER');

%% Define patching parameters

startYear = 2010;

targetTypes = ["PWR"; "BWR"; "VVER"; "HWGCR"];

%% Preserve preceding emission inventory

emissionsOriginal = emissions;

nRecords = height(emissions);

%% Identify inorganic-only emission records

needsER = emissions.Year >= startYear ...
    & emissions.Country == "Switzerland" ...
    & ismember(emissions.ReactorType, targetTypes) ...
    & isfinite(emissions.C14_inorg_GBq) ...
    & emissions.C14_inorg_GBq >= 0 ...
    & isnan(emissions.C14_org_GBq) ...
    & isnan(emissions.C14_tot_GBq) ...
    & emissions.ER_method == "not_applied";

%% Initialize ER assignment variables

assignedER = nan(nRecords,1);

assignedSD = nan(nRecords,1);

assignedN = nan(nRecords,1);

assignedMethod = repmat("not_applied", nRecords,1);

%% Stage 1: Historical reactor-specific ER

% Retain only ER values for which inorganic-only
% reconstruction is mathematically defined.

validDonor = reactorER.N_validER > 0 ...
    & isfinite(reactorER.ER_mean) ...
    & reactorER.ER_mean >= 0 ...
    & reactorER.ER_mean < 1;

donors = reactorER(validDonor,:);

%% Construct historical reporting identifiers

emissionKey = emissions.Country + "::" ...
    + emissions.Reactor + "::" ...
    + emissions.ReactorType;

donorKey = donors.Country + "::" ...
    + donors.Reactor + "::" ...
    + donors.ReactorType;

assert(numel(unique(donorKey)) == height(donors), ...
    'Duplicate historical ER donor identifiers.');

%% Match historical ER

[hasER, donorIndex] = ismember(emissionKey, donorKey);

idxHistorical = needsER & hasER;

D = donors(donorIndex(idxHistorical),:);

assignedER(idxHistorical) = D.ER_mean;

assignedSD(idxHistorical) = D.ER_std;

assignedN(idxHistorical) = D.N_validER;

assignedMethod(idxHistorical) = "historical_ER_inorg";

%% Stage 2: Country-specific ER

validDonor = countryER.N_validER > 0 ...
    & isfinite(countryER.ER_mean) ...
    & countryER.ER_mean >= 0 ...
    & countryER.ER_mean < 1;

donors = countryER(validDonor,:);

%% Construct country-reactor type identifiers

emissionKey = emissions.Country + "::" ...
    + emissions.ReactorType;

donorKey = donors.Country + "::" ...
    + donors.ReactorType;

assert(numel(unique(donorKey)) == height(donors), ...
    'Duplicate country-specific ER donor identifiers.');

%% Match country-specific ER

[hasER, donorIndex] = ismember(emissionKey, donorKey);

idxCountry = needsER ...
    & isnan(assignedER) ...
    & hasER;

D = donors(donorIndex(idxCountry),:);

assignedER(idxCountry) = D.ER_mean;

assignedSD(idxCountry) = D.ER_total_std;

assignedN(idxCountry) = D.N_validER;

assignedMethod(idxCountry) = "country_ER_inorg";

%% Stage 3: Global reactor-type-specific ER

validDonor = globalER.N_validER > 0 ...
    & isfinite(globalER.ER_mean) ...
    & globalER.ER_mean >= 0 ...
    & globalER.ER_mean < 1;

donors = globalER(validDonor,:);

assert(numel(unique(donors.ReactorType)) == height(donors), ...
    'Duplicate global ER donor identifiers.');

%% Match global ER

[hasER, donorIndex] = ismember( ...
    emissions.ReactorType, donors.ReactorType);

idxGlobal = needsER ...
    & isnan(assignedER) ...
    & hasER;

D = donors(donorIndex(idxGlobal),:);

assignedER(idxGlobal) = D.ER_mean;

assignedSD(idxGlobal) = D.ER_total_std;

assignedN(idxGlobal) = D.N_validER;

assignedMethod(idxGlobal) = "global_calc_ER_inorg";

%% Identify records eligible for patching

idx = needsER & isfinite(assignedER);

nPatched = sum(idx);

assert(nPatched > 0, ...
    'No eligible inorganic-only records found.');

assert(~any(needsER & ~idx), ...
    'Some inorganic-only records lack applicable ER.');

%% Extract assigned ER parameters

ER_mean = assignedER(idx);

ER_std = assignedSD(idx);

N_validER = assignedN(idx);

inorg = emissions.C14_inorg_GBq(idx);

%% Estimate organic emissions

org_est = inorg .* ER_mean ./ (1 - ER_mean);

%% Reconstruct total emissions for diagnostics

total_est = inorg + org_est;

%% Propagate ER variability

org_est_SD = inorg .* ER_std ...
    ./ (1 - ER_mean).^2;

%% Preserve original records in patch log

inorganicOnlyPatchLog = emissionsOriginal(idx,:);

inorganicOnlyPatchLog.OriginalRow = find(idx);

%% Apply inorganic-only patch

% Only the missing organic emission component is populated.
% Reported inorganic and total emission columns are preserved.

emissions.C14_org_GBq(idx) = org_est;

%% Record estimation metadata

emissions.ER_method(idx) = assignedMethod(idx);

emissions.ER_used(idx) = ER_mean;

emissions.ER_std_used(idx) = ER_std;

emissions.ER_N_valid(idx) = N_validER;

emissions.C14_org_est_SD_GBq(idx) = org_est_SD;

%% Complete patch log

inorganicOnlyPatchLog.Estimated_org_GBq = org_est;

inorganicOnlyPatchLog.Estimated_total_GBq = total_est;

inorganicOnlyPatchLog.ER_used = ER_mean;

inorganicOnlyPatchLog.ER_std_used = ER_std;

inorganicOnlyPatchLog.ER_N_valid = N_validER;

inorganicOnlyPatchLog.ER_method = assignedMethod(idx);

inorganicOnlyPatchLog.C14_org_est_SD_GBq = org_est_SD;

%% Validate estimated organic emissions

assert(all(isfinite(org_est) & org_est >= 0), ...
    'Invalid estimated organic emissions detected.');

assert(all(isfinite(total_est) & total_est >= 0), ...
    'Invalid reconstructed total emissions detected.');

assert(all(isnan(ER_std) | ...
    (isfinite(ER_std) & ER_std >= 0)), ...
    'Invalid ER standard deviation detected.');

%% Verify reconstructed emission ratios

% ER is undefined if the reconstructed total is zero.

valid = total_est > 0;

ER_check = org_est(valid) ./ total_est(valid);

assert(all(abs(ER_check - ER_mean(valid)) < 1e-12), ...
    'Reconstructed emission ratios are inconsistent.');

%% Verify reported inorganic emissions remain unchanged

assert(isequaln(emissions.C14_inorg_GBq, ...
    emissionsOriginal.C14_inorg_GBq), ...
    'Reported inorganic emissions were modified.');

%% Verify reported total emissions remain unchanged

assert(isequaln(emissions.C14_tot_GBq, ...
    emissionsOriginal.C14_tot_GBq), ...
    'Reported total emissions were modified.');

%% Verify all other records remain unchanged

assert(isequaln(emissions(~idx,:), ...
    emissionsOriginal(~idx,:)), ...
    'Unpatched emission records were modified.');

%% Display patch summary

fprintf('\nInorganic-only emission patch:\n\n');

fprintf('Records requiring patch  : %d\n', sum(needsER));

fprintf('Historical ER patches    : %d\n', sum(idxHistorical));

fprintf('Country ER patches       : %d\n', sum(idxCountry));

fprintf('Global ER patches        : %d\n', sum(idxGlobal));

fprintf('Total records patched    : %d\n', nPatched);

fprintf('Records remaining        : %d\n', sum(needsER & ~idx));

fprintf('Records without ER SD    : %d\n', sum(isnan(ER_std)));

%% Summarize patches by reactor and resolution

[G, inorganicOnlySummary] = findgroups( ...
    inorganicOnlyPatchLog(:, ...
    {'Country','Reactor','ReactorType', ...
    'Resolution','ER_method'}));

inorganicOnlySummary.N_patched = splitapply( ...
    @numel, inorganicOnlyPatchLog.Year, G);

inorganicOnlySummary.ER_used = splitapply( ...
    @mean, inorganicOnlyPatchLog.ER_used, G);

inorganicOnlySummary.ER_std_used = splitapply( ...
    @mean, inorganicOnlyPatchLog.ER_std_used, G);

inorganicOnlySummary.Mean_inorg_GBq = splitapply( ...
    @mean, inorganicOnlyPatchLog.C14_inorg_GBq, G);

inorganicOnlySummary.Mean_org_est_GBq = splitapply( ...
    @mean, inorganicOnlyPatchLog.Estimated_org_GBq, G);

inorganicOnlySummary.Mean_org_est_SD_GBq = splitapply( ...
    @mean, inorganicOnlyPatchLog.C14_org_est_SD_GBq, G);

fprintf('\nInorganic-only patches by reactor:\n\n');

disp(inorganicOnlySummary);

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

%% Display any remaining missing organic emissions

if any(missingAfter)

    remainingSummary = groupsummary( ...
        emissions(missingAfter,:), ...
        {'Country','ReactorType','Resolution'});

    disp(remainingSummary);

end

%% Display cumulative patching summary

fprintf('\nCumulative patching summary:\n\n');

patchSummary = groupsummary( ...
    emissions(target,:), 'ER_method');

disp(patchSummary);

%% Save updated emission inventory

% Preserve all preceding patch logs and metadata.

inventory.emissions = emissions;

inventory.inorganicOnlyPatchLog = inorganicOnlyPatchLog;

inventory.inorganicOnlySummary = inorganicOnlySummary;

inventory.inorganicOnlyMethodSummary = patchSummary;

save(fullfile(processedDir, ...
    'gaseous_emissions_inorganic_only.mat'), ...
    '-struct', 'inventory');

fprintf('\nInorganic-only patched inventory saved.\n');