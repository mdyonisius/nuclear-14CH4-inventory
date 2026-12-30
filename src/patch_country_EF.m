%% Description
% Fill missing annual organic 14C emissions using country-specific
% electricity-weighted emission factors (EF) for 2010-2023.
%
% Country EF is calculated as cumulative organic emissions
% divided by cumulative electricity production across all
% eligible domestic donors of the same reactor type.
%
% Countries with insufficient independent donor units are
% reassigned to global EF patching.
%
% Input:
%   data/processed/gaseous_emissions_historical_EF.mat
%   data/processed/country_EF.mat
%   data/processed/reactor_matching_final.mat
%
% Output:
%   data/processed/gaseous_emissions_country_EF.mat
%
% Units:
%   Electricity : GWh
%   EF          : GBq/GWh
%   Emissions   : GBq
%
% Assumptions and limitations:
%   Organic 14C emissions are used as a proxy for 14CH4.
%   Country EF is representative of domestic reactors of
%   the same reactor type without historical emission records.
%   At least three independent donor units are required.
%   Reported and ER-reconstructed emissions are included.
%   EF-generated emissions are excluded from calibration.
%   Existing emission records and historical EF patches
%   are preserved.
%   Inorganic and total 14C emissions are not estimated.
%   Uncertainty and temporal disaggregation are deferred.
%
% Dependencies:
%   patch_historical_EF.m
%   audit_country_EF.m

clc
clear
close all

%% Load processed data

project = currentProject;

processedDir = fullfile(project.RootFolder, ...
    'data','processed');

inventory = load(fullfile(processedDir, ...
    'gaseous_emissions_historical_EF.mat'));

load(fullfile(processedDir, ...
    'country_EF.mat'), ...
    'countryEF','R','U','minCountryDonors');

load(fullfile(processedDir, ...
    'reactor_matching_final.mat'), ...
    'reactorMap');

%% Define patch parameters

startYear = 2010;
endYear = 2023;

targetTypes = ["PWR","BWR","VVER"];

GWh_per_GWyr = 8760;

%% Verify consistency with previous inventory

originalRemaining = inventory.remainingEF;

originalKey = originalRemaining.ReactorID ...
    + "::" + string(originalRemaining.Year);

auditKey = R.ReactorID ...
    + "::" + string(R.Year);

assert(numel(unique(originalKey)) ...
    == height(originalRemaining), ...
    'Duplicate original remaining reactor-years.');

assert(numel(unique(auditKey)) == height(R), ...
    'Duplicate audited reactor-years.');

assert(isequal(sort(originalKey),sort(auditKey)), ...
    'Country EF audit does not match current inventory.');

assert(all(ismember(R.ProposedEF_method, ...
    ["country_EF","global_EF"])), ...
    'Unexpected EF patch classification.');

assert(all(R.Year >= startYear ...
    & R.Year <= endYear), ...
    'Unexpected year in country EF audit.');

%% Select country EF patching candidates

C = R(R.ProposedEF_method == "country_EF",:);

n = height(C);

assert(n > 0,'No eligible country EF candidates.');

fprintf('\nCountry EF patching: %d-%d\n\n', ...
    startYear,endYear);

fprintf('Recipient reactors    : %d\n', ...
    numel(unique(C.ReactorID)));

fprintf('Missing reactor-years : %d\n',n);

fprintf('Minimum donor units   : %d\n', ...
    minCountryDonors);

assert(all(isfinite(C.Electricity_supplied_GWh) ...
    & C.Electricity_supplied_GWh > 0), ...
    'Invalid electricity production.');

%% Match country EF parameters

recipientKey = C.Country + "::" + C.ReactorType;

donorKey = countryEF.Country ...
    + "::" + countryEF.ReactorType;

assert(numel(unique(donorKey)) == height(countryEF), ...
    'Duplicate country EF parameters.');

[found,loc] = ismember(recipientKey,donorKey);

assert(all(found), ...
    'Country EF parameters missing.');

D = countryEF(loc,:);

%% Verify country EF eligibility

assert(all(D.Eligible), ...
    'Ineligible country EF recipient.');

assert(all(D.N_donors >= minCountryDonors), ...
    'Insufficient independent donor units.');

assert(all(isfinite(D.EF_weighted) ...
    & D.EF_weighted >= 0), ...
    'Invalid country EF.');

assert(all(ismember(C.ReactorType,targetTypes)), ...
    'Unexpected reactor type.');

%% Verify electricity-weighted country EF

EF_check = D.Total_org_GBq ...
    ./ D.Total_electricity_GWh;

assert(all(abs(EF_check - D.EF_weighted) < 1e-12), ...
    'Country weighted EF calculation inconsistent.');

%% Verify no overlap with existing emission records

A = inventory.emissions;

A = A(A.Year >= startYear ...
    & A.Year <= endYear ...
    & ismember(A.ReactorType,targetTypes),:);

A.ReportingID = A.Country + "::" + A.Reactor;

map = unique(reactorMap(:, ...
    {'ReportingID','ReactorID'}));

existing = unique(A(:,{'ReportingID','Year'}));

assert(all(ismember(existing.ReportingID,map.ReportingID)), ...
    'Existing emission record lacks reactor mapping.');

existing = innerjoin(existing,map, ...
    'Keys','ReportingID');

existingKey = unique(existing.ReactorID ...
    + "::" + string(existing.Year));

patchKey = C.ReactorID ...
    + "::" + string(C.Year);

assert(numel(unique(patchKey)) == n, ...
    'Duplicate country EF patches.');

assert(~any(ismember(patchKey,existingKey)), ...
    'Country EF patch overlaps existing emissions.');

%% Verify no overlap with historical EF patches

H = inventory.historicalEFPatches;

historicalKey = H.ReactorID ...
    + "::" + string(H.Year);

assert(~any(ismember(patchKey,historicalKey)), ...
    'Country EF patch overlaps historical EF patches.');

%% Construct country EF patch table

countryEFPatches = C(:,{
    'Country'
    'Site'
    'ReactorType'
    'ReactorID'
    'Latitude'
    'Longitude'
    'Year'
    'Electricity_supplied_GWh'
    });

%% Assign country EF metadata

countryEFPatches.EF_method = ...
    repmat("country_EF",n,1);

countryEFPatches.EF_statistic = ...
    repmat("electricity_weighted_mean",n,1);

countryEFPatches.EF_DonorID = ...
    C.Country + "::" + C.ReactorType;

countryEFPatches.EF_used_GBq_per_GWh = ...
    D.EF_weighted;

countryEFPatches.EF_used_GBq_per_GWyr = ...
    D.EF_weighted .* GWh_per_GWyr;

countryEFPatches.CountryEF_confidence = ...
    D.Confidence;

%% Retain donor information

countryEFPatches.N_donors = D.N_donors;

countryEFPatches.N_donor_reactors = D.N_reactors;

countryEFPatches.N_donor_entity_years = ...
    D.N_entity_years;

countryEFPatches.N_reported_donor_years = ...
    D.N_reported_years;

countryEFPatches.N_ER_estimated_donor_years = ...
    D.N_ER_estimated_years;

countryEFPatches.Donor_org_GBq = ...
    D.Total_org_GBq;

countryEFPatches.Donor_electricity_GWh = ...
    D.Total_electricity_GWh;

%% Estimate annual organic 14C emissions

countryEFPatches.C14_org_GBq = ...
    countryEFPatches.EF_used_GBq_per_GWh ...
    .* countryEFPatches.Electricity_supplied_GWh;

%% Assign emission metadata

countryEFPatches.Resolution = ...
    repmat("annual",n,1);

countryEFPatches.EmissionSource = ...
    repmat("EF_estimated",n,1);

countryEFPatches.C14_inorg_GBq = nan(n,1);

countryEFPatches.C14_tot_GBq = nan(n,1);

% Uncertainty will be evaluated separately.

countryEFPatches.C14_org_est_SD_GBq = nan(n,1);

%% Verify estimated emissions

assert(all(isfinite(countryEFPatches.C14_org_GBq) ...
    & countryEFPatches.C14_org_GBq >= 0), ...
    'Invalid country EF emission estimates.');

%% Retain country EF calibration parameters

usedKeys = unique(recipientKey);

countryEFParameters = countryEF( ...
    ismember(donorKey,usedKeys),:);

%% Retain independent donor units

unitKey = U.Country + "::" + U.ReactorType;

countryEFDonors = U(ismember(unitKey,usedKeys),:);

%% Identify remaining global EF requirements

remainingEF = R(~ismember(auditKey,patchKey),:);

% Preserve original classification for provenance.
% Adopt the revised classification from the country EF audit.

remainingEF.OriginalEF_method = ...
    remainingEF.EF_method;

remainingEF.EF_method = ...
    remainingEF.ProposedEF_method;

assert(all(remainingEF.EF_method == "global_EF"), ...
    'Non-global EF requirements remain unresolved.');

assert(height(remainingEF) + n ...
    == height(originalRemaining), ...
    'Reactor-year accounting inconsistent.');

%% Identify records reassigned to global EF

countryEFFallback = remainingEF( ...
    remainingEF.OriginalEF_method == "country_EF" ...
    & remainingEF.EF_method == "global_EF",:);

%% Summarize country EF patches

countryEFSummary = summarizePatches( ...
    countryEFPatches,{'Country','ReactorType'});

countryEFTypeSummary = summarizePatches( ...
    countryEFPatches,{'ReactorType'});

countryEFYearSummary = summarizePatches( ...
    countryEFPatches,{'Year','ReactorType'});

%% Summarize remaining EF requirements

[G,remainingEFSummary] = findgroups( ...
    remainingEF(:,{'EF_method','ReactorType'}));

remainingEFSummary.N_reactors = splitapply( ...
    @(x) numel(unique(x)),remainingEF.ReactorID,G);

remainingEFSummary.N_reactor_years = splitapply( ...
    @numel,remainingEF.Year,G);

remainingEFSummary.Electricity_TWh = splitapply( ...
    @sum,remainingEF.Electricity_supplied_GWh,G) ...
    ./ 1000;

%% Verify electricity accounting

originalElectricity = sum( ...
    originalRemaining.Electricity_supplied_GWh);

patchedElectricity = sum( ...
    countryEFPatches.Electricity_supplied_GWh);

remainingElectricity = sum( ...
    remainingEF.Electricity_supplied_GWh);

assert(abs(originalElectricity ...
    - patchedElectricity ...
    - remainingElectricity) < 1e-6, ...
    'Electricity accounting inconsistent.');

%% Calculate cumulative estimated emissions

totalCountry_GBq = sum(countryEFPatches.C14_org_GBq);

totalHistorical_GBq = ...
    sum(inventory.historicalEFPatches.C14_org_GBq);

totalEF_GBq = totalHistorical_GBq + totalCountry_GBq;

%% Display patching results

fprintf('\nCountry EF patches by country and type:\n\n');

disp(countryEFSummary);

fprintf('\nCountry EF patches by year and type:\n\n');

disp(countryEFYearSummary);

fprintf('\nRemaining global EF requirements:\n\n');

disp(remainingEFSummary);

fprintf('\nCountry EF recipients reassigned to global EF:\n\n');

disp(unique(countryEFFallback(:,{
    'Country'
    'Site'
    'ReactorType'
    'N_independent_country_donors'
    })));

%% Display final accounting

fprintf('\nCountry EF patching summary:\n\n');

fprintf('Previous remaining reactor-years : %d\n', ...
    height(originalRemaining));

fprintf('Country-patched reactor-years    : %d\n',n);

fprintf('Reassigned to global EF          : %d\n', ...
    height(countryEFFallback));

fprintf('Remaining missing reactor-years  : %d\n', ...
    height(remainingEF));

fprintf('Patched electricity              : %.4f TWh\n', ...
    patchedElectricity/1000);

fprintf('Country EF organic emissions     : %.4f TBq\n', ...
    totalCountry_GBq/1000);

fprintf('Historical EF organic emissions  : %.4f TBq\n', ...
    totalHistorical_GBq/1000);

fprintf('Cumulative EF organic emissions  : %.4f TBq\n', ...
    totalEF_GBq/1000);

fprintf('Remaining electricity            : %.4f TWh\n', ...
    remainingElectricity/1000);

%% Save updated inventory

% Preserve existing emissions, historical EF patches,
% and associated provenance information.

inventory.countryEFPatches = countryEFPatches;

inventory.countryEFParameters = countryEFParameters;

inventory.countryEFDonors = countryEFDonors;

inventory.countryEFFallback = countryEFFallback;

inventory.countryEFSummary = countryEFSummary;

inventory.countryEFTypeSummary = countryEFTypeSummary;

inventory.countryEFYearSummary = countryEFYearSummary;

inventory.remainingEF = remainingEF;

inventory.remainingEFSummary = remainingEFSummary;

inventory.totalCountry_GBq = totalCountry_GBq;

inventory.totalEF_GBq = totalEF_GBq;

inventory.countryEFStatistic = ...
    "electricity_weighted_mean";

inventory.minCountryDonors = minCountryDonors;

save(fullfile(processedDir, ...
    'gaseous_emissions_country_EF.mat'), ...
    '-struct','inventory');

fprintf('\nCountry EF patching completed and saved.\n');

%% Local function: Summarize EF patches

function S = summarizePatches(T,groupVars)

    [G,S] = findgroups(T(:,groupVars));

    S.N_reactors = splitapply( ...
        @(x) numel(unique(x)),T.ReactorID,G);

    S.N_reactor_years = splitapply( ...
        @numel,T.Year,G);

    S.Electricity_TWh = splitapply( ...
        @sum,T.Electricity_supplied_GWh,G) ...
        ./ 1000;

    S.Org_GBq = splitapply( ...
        @sum,T.C14_org_GBq,G);

    S.Org_TBq = S.Org_GBq ./ 1000;

    S.EF_GBq_per_GWyr = ...
        S.Org_GBq ./ (S.Electricity_TWh .* 1000) ...
        .* 8760;

end