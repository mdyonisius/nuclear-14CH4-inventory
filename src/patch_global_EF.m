%% Description
% Complete missing annual organic 14C emissions for 2010-2023
% using global reactor-type-specific emission factors (EF).
%
% Global EF is calculated from cumulative organic emissions
% divided by cumulative electricity production.
%
% The calibration population includes reported, corrected,
% and ER-reconstructed organic emissions, excluding USA.
%
% Input:
%   data/processed/gaseous_emissions_country_EF.mat
%   data/processed/global_EF.mat
%   data/processed/reactor_matching_final.mat
%   data/processed/electricity_production_patched.mat
%
% Output:
%   data/processed/gaseous_emissions_global_EF.mat
%
% Units:
%   Electricity : GWh
%   EF          : GBq/GWh
%   Emissions   : GBq
%
% Assumptions and limitations:
%   Organic 14C emissions are used as a proxy for 14CH4.
%   Global EF is representative of reactors of the same
%   reactor type without usable historical or country EF.
%   USA donors are excluded from global EF calibration.
%   Explicit zero emissions are retained.
%   EF-generated emissions are excluded from calibration.
%   Existing emissions and previous EF patches are preserved.
%   Inorganic and total 14C emissions are not estimated.
%   Uncertainty propagation and temporal disaggregation
%   are deferred.
%   Forward patching for 2024-2025 is excluded.
%
% Dependencies:
%   patch_country_EF.m
%   audit_global_EF.m

clc
clear
close all

%% Load processed data

project = currentProject;

processedDir = fullfile(project.RootFolder, ...
    'data','processed');

inventory = load(fullfile(processedDir, ...
    'gaseous_emissions_country_EF.mat'));

load(fullfile(processedDir, ...
    'global_EF.mat'), ...
    'globalEF','U_full_noUSA');

load(fullfile(processedDir, ...
    'reactor_matching_final.mat'), ...
    'reactorMap');

load(fullfile(processedDir, ...
    'electricity_production_patched.mat'), ...
    'electricity');

%% Define patch parameters

startYear = 2010;
endYear = 2023;

targetTypes = ["PWR","BWR","VVER"];

GWh_per_GWyr = 8760;

globalEFScenario = "full_noUSA";

globalEFEstimator = "electricity_weighted";

%% Select global EF parameters

globalEFParameters = globalEF( ...
    globalEF.Scenario == globalEFScenario ...
    & globalEF.Estimator == globalEFEstimator ...
    & ismember(globalEF.ReactorType,targetTypes),:);

assert(height(globalEFParameters) ...
    == numel(targetTypes), ...
    'Unexpected number of global EF parameters.');

assert(numel(unique(globalEFParameters.ReactorType)) ...
    == numel(targetTypes), ...
    'Duplicate global EF parameters.');

assert(all(isfinite( ...
    globalEFParameters.EF_GBq_per_GWh) ...
    & globalEFParameters.EF_GBq_per_GWh >= 0), ...
    'Invalid global EF parameters.');

fprintf('\nSelected global EF parameters:\n\n');

disp(globalEFParameters(:,{
    'ReactorType'
    'Scenario'
    'Estimator'
    'N_donors'
    'N_reactors'
    'N_countries'
    'EF_GBq_per_GWyr'
    'BetweenDonor_SD_GWyr'
    }));

%% Retain global EF calibration donors

globalEFDonors = U_full_noUSA( ...
    ismember(U_full_noUSA.ReactorType,targetTypes),:);

assert(~any(globalEFDonors.Country == "USA"), ...
    'USA donors present in global calibration.');

%% Verify selected global EF against donor population

for i = 1:height(globalEFParameters)

    reactorType = globalEFParameters.ReactorType(i);

    D = globalEFDonors( ...
        globalEFDonors.ReactorType == reactorType,:);

    assert(~isempty(D), ...
        'Global EF donor population is empty.');

    EF_check = sum(D.Total_org_GBq) ...
        / sum(D.Total_electricity_GWh);

    assert(abs(EF_check ...
        - globalEFParameters.EF_GBq_per_GWh(i)) ...
        < 1e-12, ...
        'Global EF inconsistent with donor population.');

    assert(height(D) ...
        == globalEFParameters.N_donors(i), ...
        'Global EF donor count inconsistent.');

end

%% Select remaining global EF requirements

R = inventory.remainingEF;

n = height(R);

assert(n > 0, ...
    'No remaining global EF requirements.');

assert(all(R.EF_method == "global_EF"), ...
    'Unexpected EF patch classification.');

assert(all(R.Year >= startYear ...
    & R.Year <= endYear), ...
    'Unexpected year in global EF requirements.');

assert(all(ismember(R.ReactorType,targetTypes)), ...
    'Unexpected reactor type.');

assert(all(isfinite(R.Electricity_supplied_GWh) ...
    & R.Electricity_supplied_GWh > 0), ...
    'Invalid recipient electricity production.');

patchKey = R.ReactorID + "::" + string(R.Year);

assert(numel(unique(patchKey)) == n, ...
    'Duplicate global EF recipient reactor-years.');

fprintf('\nGlobal EF patching: %d-%d\n\n', ...
    startYear,endYear);

fprintf('Recipient reactors    : %d\n', ...
    numel(unique(R.ReactorID)));

fprintf('Missing reactor-years : %d\n',n);

%% Match global EF by reactor type

[found,loc] = ismember( ...
    R.ReactorType,globalEFParameters.ReactorType);

assert(all(found), ...
    'Global EF parameter missing.');

D = globalEFParameters(loc,:);

%% Verify consistency with global EF audit

for i = 1:height(globalEFParameters)

    idx = R.ReactorType ...
        == globalEFParameters.ReactorType(i);

    P = sum(R.Electricity_supplied_GWh(idx));

    expectedP = ...
        globalEFParameters.MissingElectricity_TWh(i) ...
        * 1000;

    assert(sum(idx) == ...
        globalEFParameters.N_missing_reactor_years(i), ...
        'Recipient count differs from global EF audit.');

    assert(abs(P - expectedP) ...
        < 1e-6 + 1e-10*abs(expectedP), ...
        'Recipient electricity differs from global EF audit.');

end

%% Identify existing emission coverage

A = inventory.emissions;

A = A(A.Year >= startYear ...
    & A.Year <= endYear ...
    & ismember(A.ReactorType,targetTypes),:);

A.ReportingID = A.Country + "::" + A.Reactor;

map = unique(reactorMap(:,{
    'ReportingID'
    'ReactorID'
    }));

existing = unique(A(:,{
    'ReportingID'
    'Year'
    }));

assert(all(ismember(existing.ReportingID,map.ReportingID)), ...
    'Existing emission records lack reactor mapping.');

existing = innerjoin(existing,map, ...
    'Keys','ReportingID');

existingKey = unique(existing.ReactorID ...
    + "::" + string(existing.Year));

%% Identify previous EF patches

H = inventory.historicalEFPatches;

C = inventory.countryEFPatches;

historicalKey = H.ReactorID ...
    + "::" + string(H.Year);

countryKey = C.ReactorID ...
    + "::" + string(C.Year);

%% Verify no overlapping emission estimates

assert(~any(ismember(patchKey,existingKey)), ...
    'Global EF patches overlap existing emissions.');

assert(~any(ismember(patchKey,historicalKey)), ...
    'Global EF patches overlap historical EF patches.');

assert(~any(ismember(patchKey,countryKey)), ...
    'Global EF patches overlap country EF patches.');

%% Construct global EF patch table

globalEFPatches = R(:,{
    'Country'
    'Site'
    'ReactorType'
    'ReactorID'
    'Latitude'
    'Longitude'
    'Year'
    'Electricity_supplied_GWh'
    });

%% Assign global EF metadata

globalEFPatches.EF_method = ...
    repmat("global_EF",n,1);

globalEFPatches.EF_statistic = ...
    repmat(globalEFEstimator,n,1);

globalEFPatches.EF_scenario = ...
    repmat(globalEFScenario,n,1);

globalEFPatches.EF_DonorID = ...
    "global::" + R.ReactorType ...
    + "::" + globalEFScenario;

globalEFPatches.EF_used_GBq_per_GWh = ...
    D.EF_GBq_per_GWh;

globalEFPatches.EF_used_GBq_per_GWyr = ...
    D.EF_GBq_per_GWyr;

%% Retain donor information

globalEFPatches.N_donors = D.N_donors;

globalEFPatches.N_donor_reactors = D.N_reactors;

globalEFPatches.N_donor_countries = D.N_countries;

globalEFPatches.N_donor_entity_years = ...
    D.N_entity_years;

globalEFPatches.N_reported_donor_years = ...
    D.N_reported_years;

globalEFPatches.N_ER_estimated_donor_years = ...
    D.N_ER_estimated_years;

% Between-donor variability is retained for later analysis.
% It is not assigned directly as EF estimation uncertainty.

globalEFPatches.BetweenDonor_SD_GWyr = ...
    D.BetweenDonor_SD_GWyr;

%% Estimate annual organic 14C emissions

globalEFPatches.C14_org_GBq = ...
    globalEFPatches.EF_used_GBq_per_GWh ...
    .* globalEFPatches.Electricity_supplied_GWh;

%% Assign emission metadata

globalEFPatches.Resolution = ...
    repmat("annual",n,1);

globalEFPatches.EmissionSource = ...
    repmat("EF_estimated",n,1);

globalEFPatches.C14_inorg_GBq = nan(n,1);

globalEFPatches.C14_tot_GBq = nan(n,1);

globalEFPatches.C14_org_est_SD_GBq = nan(n,1);

assert(all(isfinite(globalEFPatches.C14_org_GBq) ...
    & globalEFPatches.C14_org_GBq >= 0), ...
    'Invalid global EF emission estimates.');

%% Verify estimated emissions against audit

for i = 1:height(globalEFParameters)

    idx = globalEFPatches.ReactorType ...
        == globalEFParameters.ReactorType(i);

    estimated = sum( ...
        globalEFPatches.C14_org_GBq(idx));

    expected = globalEFParameters.Patch_TBq(i)*1000;

    assert(abs(estimated - expected) ...
        < 1e-6 + 1e-10*abs(expected), ...
        'Estimated emissions differ from global EF audit.');

end

%% Update remaining EF requirements

remainingEF = R(~ismember( ...
    R.ReactorID + "::" + string(R.Year), ...
    patchKey),:);

assert(isempty(remainingEF), ...
    'Unresolved global EF requirements remain.');

%% Verify historical inventory completeness

% Independently verify that every PWR, BWR and VVER
% reactor-year with positive electricity production
% has an emission constraint.

P = electricity( ...
    electricity.Year >= startYear ...
    & electricity.Year <= endYear ...
    & ismember(electricity.ReactorType,targetTypes) ...
    & isfinite(electricity.Electricity_supplied_GWh) ...
    & electricity.Electricity_supplied_GWh > 0,:);

P.ReactorID = P.Country + "::" + P.Site;

powerKey = P.ReactorID + "::" + string(P.Year);

assert(numel(unique(powerKey)) == height(P), ...
    'Duplicate electricity reactor-years.');

allEFKeys = [
    historicalKey
    countryKey
    patchKey
    ];

assert(numel(unique(allEFKeys)) == numel(allEFKeys), ...
    'Duplicate EF-generated emission constraints.');

assert(~any(ismember(allEFKeys,existingKey)), ...
    'EF-generated estimates overlap existing emissions.');

assert(all(ismember(allEFKeys,powerKey)), ...
    'EF-generated estimate lacks positive electricity.');

allCoveredKeys = unique([
    existingKey
    allEFKeys
    ]);

uncovered = ~ismember(powerKey,allCoveredKeys);

uncoveredReactors = P(uncovered,:);

if any(uncovered)

    disp(uncoveredReactors(:,{
        'Country'
        'Site'
        'ReactorType'
        'Year'
        }));

end

assert(~any(uncovered), ...
    'Historical inventory has uncovered reactor-years.');

%% Summarize global EF patches

globalEFTypeSummary = summarizePatches( ...
    globalEFPatches,{'ReactorType'});

globalEFCountrySummary = summarizePatches( ...
    globalEFPatches,{'Country','ReactorType'});

globalEFYearSummary = summarizePatches( ...
    globalEFPatches,{'Year','ReactorType'});

%% Calculate cumulative emission inventory

E = inventory.emissions;

idx = E.Year >= startYear ...
    & E.Year <= endYear ...
    & ismember(E.ReactorType, ...
    ["PWR","BWR","VVER","HWGCR"]);

E = E(idx,:);

assert(all(isfinite(E.C14_org_GBq) ...
    & E.C14_org_GBq >= 0), ...
    'Invalid reconciled organic emissions.');

baseOrg_GBq = sum(E.C14_org_GBq);

totalHistorical_GBq = sum(H.C14_org_GBq);

totalCountry_GBq = sum(C.C14_org_GBq);

totalGlobal_GBq = sum( ...
    globalEFPatches.C14_org_GBq);

totalEF_GBq = totalHistorical_GBq ...
    + totalCountry_GBq ...
    + totalGlobal_GBq;

totalInventory_GBq = baseOrg_GBq ...
    + totalEF_GBq;

%% Calculate annual emission inventory

years = (startYear:endYear).';

annualInventory = table(years, ...
    'VariableNames',{'Year'});

nYears = height(annualInventory);

annualInventory.Reconciled_GBq = zeros(nYears,1);

annualInventory.HistoricalEF_GBq = zeros(nYears,1);

annualInventory.CountryEF_GBq = zeros(nYears,1);

annualInventory.GlobalEF_GBq = zeros(nYears,1);

for i = 1:nYears

    y = years(i);

    annualInventory.Reconciled_GBq(i) = ...
        sum(E.C14_org_GBq(E.Year == y));

    annualInventory.HistoricalEF_GBq(i) = ...
        sum(H.C14_org_GBq(H.Year == y));

    annualInventory.CountryEF_GBq(i) = ...
        sum(C.C14_org_GBq(C.Year == y));

    annualInventory.GlobalEF_GBq(i) = ...
        sum(globalEFPatches.C14_org_GBq( ...
        globalEFPatches.Year == y));

end

annualInventory.Total_GBq = ...
    annualInventory.Reconciled_GBq ...
    + annualInventory.HistoricalEF_GBq ...
    + annualInventory.CountryEF_GBq ...
    + annualInventory.GlobalEF_GBq;

annualInventory.Total_TBq = ...
    annualInventory.Total_GBq ./ 1000;

annualInventory.GlobalEF_pct = ...
    100 .* annualInventory.GlobalEF_GBq ...
    ./ annualInventory.Total_GBq;

annualInventory.TotalEF_pct = ...
    100 .* (annualInventory.HistoricalEF_GBq ...
    + annualInventory.CountryEF_GBq ...
    + annualInventory.GlobalEF_GBq) ...
    ./ annualInventory.Total_GBq;

%% Verify cumulative activity accounting

assert(abs(sum(annualInventory.Total_GBq) ...
    - totalInventory_GBq) < 1e-6, ...
    'Annual inventory activity accounting inconsistent.');

%% Summarize cumulative emissions by constraint

inventorySummary = table( ...
    [
    "Reconciled"
    "Historical_EF"
    "Country_EF"
    "Global_EF"
    ], ...
    [
    baseOrg_GBq
    totalHistorical_GBq
    totalCountry_GBq
    totalGlobal_GBq
    ], ...
    'VariableNames',{'EmissionSource','Org_GBq'});

inventorySummary.Org_TBq = ...
    inventorySummary.Org_GBq ./ 1000;

inventorySummary.MeanAnnual_TBq = ...
    inventorySummary.Org_TBq ./ nYears;

inventorySummary.Contribution_pct = ...
    100 .* inventorySummary.Org_GBq ...
    ./ totalInventory_GBq;

%% Display results

fprintf('\nGlobal EF patches by reactor type:\n\n');

disp(globalEFTypeSummary);

fprintf('\nGlobal EF patches by country:\n\n');

disp(globalEFCountrySummary);

fprintf('\nGlobal EF patches by year:\n\n');

disp(globalEFYearSummary);

fprintf('\nCompleted historical annual inventory:\n\n');

disp(annualInventory);

fprintf('\nCumulative inventory by emission source:\n\n');

disp(inventorySummary);

%% Display final accounting

fprintf('\nGlobal EF patching summary:\n\n');

fprintf('Global-patched reactors       : %d\n', ...
    numel(unique(globalEFPatches.ReactorID)));

fprintf('Global-patched reactor-years  : %d\n',n);

fprintf('Patched electricity           : %.4f TWh\n', ...
    sum(globalEFPatches.Electricity_supplied_GWh)/1000);

fprintf('Global EF organic emissions   : %.4f TBq\n', ...
    totalGlobal_GBq/1000);

fprintf('Cumulative EF emissions       : %.4f TBq\n', ...
    totalEF_GBq/1000);

fprintf('Remaining EF requirements     : %d\n', ...
    height(remainingEF));

fprintf('Operating reactor-years       : %d\n', ...
    height(P));

fprintf('Uncovered reactor-years       : %d\n', ...
    height(uncoveredReactors));

fprintf('\nCompleted 2010-2023 inventory:\n\n');

fprintf('Cumulative organic emissions  : %.4f TBq\n', ...
    totalInventory_GBq/1000);

fprintf('Mean annual organic emissions : %.4f TBq/yr\n', ...
    totalInventory_GBq/1000/nYears);

fprintf('EF-estimated contribution     : %.2f %%\n', ...
    100*totalEF_GBq/totalInventory_GBq);

fprintf('Global EF contribution        : %.2f %%\n', ...
    100*totalGlobal_GBq/totalInventory_GBq);

%% Save completed historical inventory

inventory.globalEFPatches = globalEFPatches;

inventory.globalEFParameters = globalEFParameters;

inventory.globalEFDonors = globalEFDonors;

inventory.globalEFTypeSummary = globalEFTypeSummary;

inventory.globalEFCountrySummary = globalEFCountrySummary;

inventory.globalEFYearSummary = globalEFYearSummary;

inventory.globalEFScenario = globalEFScenario;

inventory.globalEFEstimator = globalEFEstimator;

inventory.remainingEF = remainingEF;

% No remaining historical EF requirements.

inventory.remainingEFSummary = ...
    inventory.remainingEFSummary([],:);

inventory.uncoveredReactors = uncoveredReactors;

inventory.totalGlobal_GBq = totalGlobal_GBq;

inventory.totalEF_GBq = totalEF_GBq;

inventory.totalInventory_GBq = totalInventory_GBq;

inventory.annualInventory = annualInventory;

inventory.inventorySummary = inventorySummary;

save(fullfile(processedDir, ...
    'gaseous_emissions_global_EF.mat'), ...
    '-struct','inventory');

fprintf('\nGlobal EF patching completed and saved.\n');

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