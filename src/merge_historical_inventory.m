%% Description
% Merge reconciled gaseous emissions and historical, country,
% and global EF patches into a unified 2010-2023 inventory.
%
% Standardize emission estimation methods while preserving
% detailed provenance, original temporal resolution, reporting
% entities, reactor membership, ER and EF parameters.
%
% Input:
%   data/processed/gaseous_emissions_global_EF.mat
%   data/processed/reactor_matching_final.mat
%
% Output:
%   data/processed/gaseous_emissions_merged.mat
%
% Units:
%   Emissions   : GBq
%   Electricity : GWh
%   EF          : GBq/GWh
%   ER          : dimensionless
%
% Assumptions and limitations:
%   Organic 14C emissions are used as a proxy for 14CH4.
%   Grouped emission records remain grouped.
%   Original temporal resolutions are preserved.
%   Explicit zero total emissions are classified as reported,
%   with separate provenance identifying inferred organic zeros.
%   Slovenia's correction is retained with separate provenance.
%   Missing uncertainty estimates remain NaN.
%   No spatial or temporal disaggregation is performed.
%   Forward estimates for 2024-2025 are excluded.
%
% Dependencies:
%   patch_global_EF.m
%   match_reactors_manual.m

clc
clear
close all

%% Load processed data

project = currentProject;

processedDir = fullfile(project.RootFolder, ...
    'data','processed');

inventory = load(fullfile(processedDir, ...
    'gaseous_emissions_global_EF.mat'));

load(fullfile(processedDir, ...
    'reactor_matching_final.mat'),'reactorMap');

%% Define inventory parameters

startYear = 2010;
endYear = 2023;

targetTypes = ["PWR","BWR","VVER","HWGCR"];

emissionMethods = [
    "reported"
    "historical_ER"
    "country_ER"
    "global_ER"
    "historical_EF"
    "country_EF"
    "global_EF"
    ];

%% Select reconciled gaseous emissions

E = inventory.emissions;

idx = E.Year >= startYear ...
    & E.Year <= endYear ...
    & ismember(E.ReactorType,targetTypes);

sourceRows = find(idx);

E = E(idx,:);

n = height(E);

%% Initialize standardized emission table

M = initializeTable(n);

%% Transfer gaseous emission records

M.Country = string(E.Country);

M.Reactor = string(E.Reactor);

M.ReactorType = string(E.ReactorType);

M.ReportingID = M.Country + "::" + M.Reactor;

M.Year = E.Year;

M.Month = E.Month;

M.Week = E.Week;

M.Resolution = string(E.Resolution);

M.C14_org_GBq = E.C14_org_GBq;

M.C14_inorg_GBq = E.C14_inorg_GBq;

M.C14_tot_GBq = E.C14_tot_GBq;

M.C14_org_est_SD_GBq = E.C14_org_est_SD_GBq;

%% Retain original source information

M.SourceFile = string(E.SourceFile);

M.Comments = string(E.Comments);

M.SourceTable = repmat("emissions",n,1);

M.SourceRow = sourceRows;

%% Retain ER parameters

M.ER_method = string(E.ER_method);

M.ER_used = E.ER_used;

M.ER_std_used = E.ER_std_used;

M.ER_N_valid = E.ER_N_valid;

%% Classify reported organic emissions

idx = M.ER_method == "not_applied";

M.EmissionMethod(idx) = "reported";

M.EmissionProvenance(idx) = "reported_organic";

M.OrganicDirectlyReported(idx) = true;

%% Identify Slovenia correction

% Identify records affected by the existing Slovenia correction
% according to the selection rule used in patch_slovenia_ER.m.

idx = M.Country == "Slovenia" ...
    & M.Reactor == "Krsko" ...
    & M.ReactorType == "PWR" ...
    & M.ER_method == "not_applied" ...
    & isfinite(M.C14_org_GBq) ...
    & isfinite(M.C14_inorg_GBq) ...
    & M.C14_org_GBq >= 0 ...
    & M.C14_inorg_GBq >= 0;

M.EmissionProvenance(idx) = "Slovenia_corrected";

M.OrganicDirectlyReported(idx) = false;

%% Identify explicit zero total emissions

idx = M.ER_method == "zero_total";

M.EmissionMethod(idx) = "reported";

M.EmissionProvenance(idx) = "zero_total";

% Organic zero inferred from explicitly reported total zero.

M.OrganicDirectlyReported(idx) = false;

%% Classify historical ER reconstruction

idx = ismember(M.ER_method, ...
    ["historical_ER","historical_ER_inorg"]);

M.EmissionMethod(idx) = "historical_ER";

M.ER_DonorID(idx) = M.ReportingID(idx);

%% Classify country ER reconstruction

idx = ismember(M.ER_method, ...
    ["country_ER","country_ER_inorg"]);

M.EmissionMethod(idx) = "country_ER";

M.ER_DonorID(idx) = ...
    M.Country(idx) + "::" + M.ReactorType(idx);

%% Classify global ER reconstruction

idx = ismember(M.ER_method, ...
    ["global_calc_ER","global_calc_ER_inorg"]);

M.EmissionMethod(idx) = "global_ER";

M.ER_DonorID(idx) = ...
    "global::" + M.ReactorType(idx) + "::calculated_ER";

%% Distinguish total-only and inorganic-only reconstruction

idx = ismember(M.ER_method,[
    "historical_ER"
    "country_ER"
    "global_calc_ER"
    ]);

M.EmissionProvenance(idx) = ...
    "ER_from_total";

idx = ismember(M.ER_method,[
    "historical_ER_inorg"
    "country_ER_inorg"
    "global_calc_ER_inorg"
    ]);

M.EmissionProvenance(idx) = ...
    "ER_from_inorganic";

%% Verify emission method classification

idx = M.EmissionMethod == "";

if any(idx)

    disp(unique(M.ER_method(idx)));

end

assert(~any(idx), ...
    'Unclassified gaseous emission methods.');

%% Assign reactor membership

% Individual records receive a ReactorID.
% Grouped records retain all associated ReactorIDs without
% allocating their emissions to individual reactors.

map = unique(reactorMap(:,{
    'ReportingID'
    'ReactorID'
    }));

reportingIDs = unique(M.ReportingID);

for i = 1:numel(reportingIDs)

    reportingID = reportingIDs(i);

    ids = unique(string(map.ReactorID( ...
        map.ReportingID == reportingID)));

    assert(~isempty(ids), ...
        'Reporting entity lacks reactor mapping.');

    idx = find(M.ReportingID == reportingID);

    M.N_reactors(idx) = numel(ids);

    M.ReactorIDs(idx) = repmat({ids},numel(idx),1);

    if numel(ids) == 1

        M.ReactorID(idx) = ids;

    else

        M.IsGrouped(idx) = true;

    end

end

%% Standardize historical EF patches

H = convertEFPatches( ...
    inventory.historicalEFPatches, ...
    "historicalEFPatches", ...
    "historical_EF");

%% Standardize country EF patches

C = convertEFPatches( ...
    inventory.countryEFPatches, ...
    "countryEFPatches", ...
    "country_EF");

%% Standardize global EF patches

G = convertEFPatches( ...
    inventory.globalEFPatches, ...
    "globalEFPatches", ...
    "global_EF");

%% Merge all four emission tables

mergedEmissions = [
    M
    H
    C
    G
    ];

mergedEmissions = sortrows(mergedEmissions,{
    'Country'
    'ReactorType'
    'Reactor'
    'Year'
    'Month'
    'Week'
    });

%% Verify merged record count

expectedRows = height(M) ...
    + height(H) ...
    + height(C) ...
    + height(G);

assert(height(mergedEmissions) == expectedRows, ...
    'Merged record count inconsistent.');

%% Verify standardized emission methods

assert(all(ismember( ...
    mergedEmissions.EmissionMethod,emissionMethods)), ...
    'Unexpected emission method.');

assert(all(mergedEmissions.EmissionProvenance ~= ""), ...
    'Missing emission provenance.');

%% Verify organic emissions

assert(all(isfinite(mergedEmissions.C14_org_GBq) ...
    & mergedEmissions.C14_org_GBq >= 0), ...
    'Invalid organic emissions in merged inventory.');

%% Verify cumulative activity conservation

activityBefore_GBq = ...
    sum(M.C14_org_GBq) ...
    + sum(H.C14_org_GBq) ...
    + sum(C.C14_org_GBq) ...
    + sum(G.C14_org_GBq);

activityAfter_GBq = ...
    sum(mergedEmissions.C14_org_GBq);

activityDifference_GBq = ...
    activityAfter_GBq - activityBefore_GBq;

assert(abs(activityDifference_GBq) < 1e-6, ...
    'Activity not conserved during merging.');

assert(abs(activityAfter_GBq ...
    - inventory.totalInventory_GBq) < 1e-6, ...
    'Merged activity differs from historical inventory.');

%% Verify annual activity conservation

years = (startYear:endYear).';

annualCheck = table(years, ...
    'VariableNames',{'Year'});

annualCheck.Before_GBq = nan(numel(years),1);

annualCheck.After_GBq = nan(numel(years),1);

for i = 1:numel(years)

    y = years(i);

    annualCheck.Before_GBq(i) = ...
        inventory.annualInventory.Total_GBq( ...
        inventory.annualInventory.Year == y);

    annualCheck.After_GBq(i) = ...
        sum(mergedEmissions.C14_org_GBq( ...
        mergedEmissions.Year == y));

end

annualCheck.Difference_GBq = ...
    annualCheck.After_GBq - annualCheck.Before_GBq;

assert(all(abs(annualCheck.Difference_GBq) < 1e-6), ...
    'Annual activity not conserved.');

%% Summarize emissions by estimation method

methodSummary = summarizeEmissions( ...
    mergedEmissions,{'EmissionMethod'});

[~,loc] = ismember(emissionMethods, ...
    methodSummary.EmissionMethod);

methodSummary = methodSummary(loc(loc > 0),:);

methodSummary.MeanAnnual_TBq = ...
    methodSummary.Org_TBq ./ numel(years);

methodSummary.Contribution_pct = ...
    100 .* methodSummary.Org_GBq ...
    ./ activityAfter_GBq;

%% Summarize detailed emission provenance

provenanceSummary = summarizeEmissions( ...
    mergedEmissions,{
    'EmissionMethod'
    'EmissionProvenance'
    });

%% Summarize annual emissions by estimation method

annualMethodSummary = summarizeEmissions( ...
    mergedEmissions,{
    'Year'
    'EmissionMethod'
    });

%% Summarize emissions by reactor type and method

typeMethodSummary = summarizeEmissions( ...
    mergedEmissions,{
    'ReactorType'
    'EmissionMethod'
    });

%% Summarize temporal resolution

resolutionSummary = summarizeEmissions( ...
    mergedEmissions,{'Resolution'});

%% Summarize individual and grouped emissions

groupSummary = summarizeEmissions( ...
    mergedEmissions,{'IsGrouped'});

%% Display results

fprintf('\nMerged historical inventory by estimation method:\n\n');

disp(methodSummary);

fprintf('\nDetailed emission provenance:\n\n');

disp(provenanceSummary);

fprintf('\nEmissions by reactor type and method:\n\n');

disp(typeMethodSummary);

fprintf('\nTemporal resolution summary:\n\n');

disp(resolutionSummary);

fprintf('\nIndividual and grouped emission records:\n\n');

disp(groupSummary);

fprintf('\nAnnual activity conservation:\n\n');

disp(annualCheck);

%% Display final accounting

fprintf('\nHistorical inventory merger summary:\n\n');

fprintf('Reconciled gaseous records : %d\n',height(M));

fprintf('Historical EF records      : %d\n',height(H));

fprintf('Country EF records         : %d\n',height(C));

fprintf('Global EF records          : %d\n',height(G));

fprintf('Total merged records       : %d\n', ...
    height(mergedEmissions));

fprintf('Individual records         : %d\n', ...
    sum(~mergedEmissions.IsGrouped));

fprintf('Grouped records            : %d\n', ...
    sum(mergedEmissions.IsGrouped));

fprintf('Activity before merging    : %.8f GBq\n', ...
    activityBefore_GBq);

fprintf('Activity after merging     : %.8f GBq\n', ...
    activityAfter_GBq);

fprintf('Activity difference        : %.8f GBq\n', ...
    activityDifference_GBq);

fprintf('Cumulative emissions       : %.4f TBq\n', ...
    activityAfter_GBq/1000);

fprintf('Mean annual emissions      : %.4f TBq/yr\n', ...
    activityAfter_GBq/1000/numel(years));

%% Save merged historical inventory

% Retain all original tables and patch logs so every merged
% record can be traced back to its original source.

inventory.mergedEmissions = mergedEmissions;

inventory.emissionMethods = emissionMethods;

inventory.methodSummary = methodSummary;

inventory.provenanceSummary = provenanceSummary;

inventory.annualMethodSummary = annualMethodSummary;

inventory.typeMethodSummary = typeMethodSummary;

inventory.mergedResolutionSummary = resolutionSummary;

inventory.groupSummary = groupSummary;

inventory.annualMergeCheck = annualCheck;

inventory.mergeActivityDifference_GBq = ...
    activityDifference_GBq;

save(fullfile(processedDir, ...
    'gaseous_emissions_merged.mat'), ...
    '-struct','inventory');

fprintf('\nHistorical inventory merger completed and saved.\n');

%% Local function: Initialize standardized table

function T = initializeTable(n)

    T = table;

    %% Identification

    T.Country = strings(n,1);
    T.Reactor = strings(n,1);
    T.ReactorType = strings(n,1);

    T.ReportingID = strings(n,1);
    T.ReactorID = strings(n,1);
    T.ReactorIDs = cell(n,1);

    T.N_reactors = zeros(n,1);
    T.IsGrouped = false(n,1);

    %% Spatial information

    T.Latitude = nan(n,1);
    T.Longitude = nan(n,1);

    %% Temporal information

    T.Year = nan(n,1);
    T.Month = nan(n,1);
    T.Week = nan(n,1);

    T.Resolution = strings(n,1);

    %% Emissions and electricity

    T.C14_org_GBq = nan(n,1);
    T.C14_inorg_GBq = nan(n,1);
    T.C14_tot_GBq = nan(n,1);

    T.C14_org_est_SD_GBq = nan(n,1);

    T.Electricity_GWh = nan(n,1);

    %% Standardized estimation method

    T.EmissionMethod = strings(n,1);
    T.EmissionProvenance = strings(n,1);

    T.OrganicDirectlyReported = false(n,1);

    %% ER information

    T.ER_method = strings(n,1);
    T.ER_DonorID = strings(n,1);

    T.ER_used = nan(n,1);
    T.ER_std_used = nan(n,1);
    T.ER_N_valid = nan(n,1);

    %% EF information

    T.EF_method = strings(n,1);
    T.EF_statistic = strings(n,1);
    T.EF_scenario = strings(n,1);
    T.EF_DonorID = strings(n,1);

    T.EF_used_GBq_per_GWh = nan(n,1);
    T.EF_used_GBq_per_GWyr = nan(n,1);

    %% Source information

    T.SourceFile = strings(n,1);
    T.SourceTable = strings(n,1);

    T.SourceRow = nan(n,1);

    T.Comments = strings(n,1);

end

%% Local function: Standardize EF patch records

function T = convertEFPatches(P,sourceTable,method)

    n = height(P);

    T = initializeTable(n);

    %% Reactor identification

    T.Country = string(P.Country);
    T.Reactor = string(P.Site);
    T.ReactorType = string(P.ReactorType);

    T.ReactorID = string(P.ReactorID);

    T.N_reactors = ones(n,1);

    for i = 1:n

        T.ReactorIDs{i} = T.ReactorID(i);

    end

    %% Spatial and temporal information

    T.Latitude = P.Latitude;
    T.Longitude = P.Longitude;

    T.Year = P.Year;

    T.Resolution = string(P.Resolution);

    %% Emissions and electricity

    T.C14_org_GBq = P.C14_org_GBq;

    T.C14_inorg_GBq = P.C14_inorg_GBq;

    T.C14_tot_GBq = P.C14_tot_GBq;

    T.C14_org_est_SD_GBq = P.C14_org_est_SD_GBq;

    T.Electricity_GWh = P.Electricity_supplied_GWh;

    %% Estimation method

    T.EmissionMethod = repmat(method,n,1);

    T.EmissionProvenance = string(P.EF_method);

    T.EF_method = string(P.EF_method);

    T.EF_statistic = string(P.EF_statistic);

    T.EF_used_GBq_per_GWh = ...
        P.EF_used_GBq_per_GWh;

    T.EF_used_GBq_per_GWyr = ...
        P.EF_used_GBq_per_GWyr;

    %% Retain EF donor identifiers

    if method == "historical_EF"

        T.EF_DonorID = string(P.HistoricalDonorID);

    else

        T.EF_DonorID = string(P.EF_DonorID);

    end

    if ismember('EF_scenario', ...
            P.Properties.VariableNames)

        T.EF_scenario = string(P.EF_scenario);

    end

    %% Retain source information

    T.SourceTable = repmat(sourceTable,n,1);

    T.SourceRow = (1:n).';

end

%% Local function: Summarize emissions

function S = summarizeEmissions(T,groupVars)

    [G,S] = findgroups(T(:,groupVars));

    S.N_records = splitapply( ...
        @numel,T.Year,G);

    S.Org_GBq = splitapply( ...
        @sum,T.C14_org_GBq,G);

    S.Org_TBq = S.Org_GBq ./ 1000;

end