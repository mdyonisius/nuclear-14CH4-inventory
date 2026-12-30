%% Description
% Apply a systematic correction to the reported organic and inorganic
% gaseous 14C emissions from the Krsko nuclear power plant in Slovenia.
%
% Scientific rationale:
%   The original annual gaseous emission records for Krsko yield:
%
%       Mean ER             = 0.24994
%       Interannual SD      = 0.23409 (sample standard deviation)
%       Valid annual ER     = 9
%
%   This organic emission ratio is substantially lower than the
%   canonical PWR emission ratio of 0.76 from Zazzeri et al. (2018).
%
%   Reversing the organic and inorganic emission components yields
%   a mean ER of approximately 0.75006, which is consistent with
%   the canonical PWR emission ratio and other PWR observations.
%
%   We therefore make an explicit methodological decision to treat
%   the Slovenian speciation data as potentially systematically
%   reversed and swap the reported organic and inorganic emissions.
%
%   This correction is based on value judgment. It has not been independently confirmed
%   against the original national emission reports.
%
% Methodology:
%   1. Select Krsko PWR emission records from 2010 onward.
%   2. Identify records with quantified, non-negative organic and
%      inorganic emission components.
%   3. Swap the organic and inorganic emission components.
%   4. Preserve the original reported total gaseous 14C emissions.
%   5. Verify conservation of the sum of speciated emissions.
%   6. Document all modified records in a separate patch log.
%   7. Save a patched gaseous emissions dataset for downstream use.
%
% Input:
%   data/processed/gaseous_emissions.mat
%
% Output:
%   data/processed/gaseous_emissions_patched.mat
%
%   emissions : Patched gaseous emission table.
%   patchLog  : Original affected records and corrected values.
%
% Assumptions and limitations:
%   The suspected reversal is assumed to be systematic rather than
%   restricted to individual reporting years.
%
%   The correction is applied across all available reporting
%   resolutions from 2010 onward for temporal consistency.
%
%   Total-only emission records remain unchanged.
%   Records with only one quantified species are not automatically
%   corrected and are flagged for additional review.
%
%   Swapping the emission components changes the mean ER but does
%   not change its interannual variance.
%
%   The original raw CSV files, imported MAT file, and source
%   comments remain unchanged.
%
%   This methodological decision should be revisited if independent
%   speciation measurements become available.
%
% Dependencies:
%   import_emissions.m
%   audit_reactor_ER.m (initial scientific assessment)
%   audit_local_ER.m   (initial scientific assessment)

clc
clear
close all

%% Load original gaseous emission data

project = currentProject;
rootDir = project.RootFolder;

processedDir = fullfile(rootDir, 'data', 'processed');

load(fullfile(processedDir, 'gaseous_emissions.mat'));

%% Define patch parameters

startYear = 2010;

country = "Slovenia";
reactor = "Krsko";
reactorType = "PWR";

%% Identify relevant emission records

target = emissions.Country == country ...
    & emissions.Reactor == reactor ...
    & emissions.ReactorType == reactorType ...
    & emissions.Year >= startYear;

%% Identify records with quantified organic and inorganic emissions

idx = target ...
    & isfinite(emissions.C14_org_GBq) ...
    & isfinite(emissions.C14_inorg_GBq) ...
    & emissions.C14_org_GBq >= 0 ...
    & emissions.C14_inorg_GBq >= 0;

assert(any(idx), 'No valid Krsko speciation records found.');

%% Preserve original records for provenance

patchLog = emissions(idx,:);

originalOrg = emissions.C14_org_GBq(idx);
originalInorg = emissions.C14_inorg_GBq(idx);
originalTotal = emissions.C14_tot_GBq(idx);

%% Swap organic and inorganic emission components

emissions.C14_org_GBq(idx) = originalInorg;

emissions.C14_inorg_GBq(idx) = originalOrg;

%% Document corrected values

patchLog.Patched_org_GBq = emissions.C14_org_GBq(idx);

patchLog.Patched_inorg_GBq = emissions.C14_inorg_GBq(idx);

patchLog.PatchReason = repmat( ...
    "Suspected systematic organic/inorganic reversal", ...
    height(patchLog),1);

%% Verify conservation of total emissions

totalBefore = originalOrg + originalInorg;

totalAfter = emissions.C14_org_GBq(idx) ...
    + emissions.C14_inorg_GBq(idx);

assert(isequaln(totalBefore, totalAfter), ...
    'Speciated emission totals changed during patching.');

assert(isequaln(originalTotal, ...
    emissions.C14_tot_GBq(idx)), ...
    'Reported total emissions changed during patching.');

%% Calculate annual ER before and after patching

validAnnual = patchLog.Resolution == "annual" ...
    & totalBefore > 0;

ER_before = originalOrg(validAnnual) ...
    ./ totalBefore(validAnnual);

ER_after = patchLog.Patched_org_GBq(validAnnual) ...
    ./ totalAfter(validAnnual);

%% Identify records with only one quantified species

partial = target & xor( ...
    isfinite(emissions.C14_org_GBq), ...
    isfinite(emissions.C14_inorg_GBq));

if any(partial)

    warning(['Krsko contains partially speciated records. ' ...
        'These records were not patched.']);

    disp(emissions(partial,:));

end

%% Summarize patch results

fprintf('\nSlovenia ER patch summary:\n\n');

fprintf('Total Krsko records          : %d\n', sum(target));

fprintf('Patched records              : %d\n', sum(idx));

fprintf('Partially speciated records  : %d\n', sum(partial));

fprintf('Valid annual ER observations : %d\n', numel(ER_before));

fprintf('\nBefore patching:\n');

fprintf('Mean ER     : %.6f\n', mean(ER_before));
fprintf('ER variance : %.6f\n', var(ER_before));
fprintf('ER SD       : %.6f\n', std(ER_before));

fprintf('\nAfter patching:\n');

fprintf('Mean ER     : %.6f\n', mean(ER_after));
fprintf('ER variance : %.6f\n', var(ER_after));
fprintf('ER SD       : %.6f\n', std(ER_after));

%% Display annual patch results

disp(table(patchLog.Year(validAnnual), ...
    ER_before, ER_after, ...
    'VariableNames', {'Year','Original_ER','Patched_ER'}));

%% Save patched gaseous emission data

save(fullfile(processedDir, ...
    'gaseous_emissions_patched.mat'), ...
    'emissions', 'patchLog');

fprintf('\nPatched gaseous emission dataset saved.\n');