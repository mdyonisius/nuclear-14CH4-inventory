%% Description
% Fill missing annual organic 14C emissions using historical
% electricity-weighted emission factors (EF) for 2010-2023.
%
% Historical EF is calculated as cumulative organic emissions
% divided by cumulative electricity production.
%
% Individual reactor EF takes precedence over grouped reactor EF.
% For grouped reporting entities, individual member reactors
% inherit the historical EF of their reporting group.
%
% Input:
%   data/processed/gaseous_emissions_reconciled.mat
%   data/processed/reactor_EF.mat
%   data/processed/EF_patch_requirements.mat
%   data/processed/reactor_matching_final.mat
%
% Output:
%   data/processed/gaseous_emissions_historical_EF.mat
%
%   emissions           : Existing reconciled emission records.
%   historicalEFPatches : New annual individual reactor estimates.
%   remainingEF         : Unresolved country/global EF requirements.
%   historicalEFSummary : Patch summary by method.
%
% Units:
%   Electricity : GWh
%   EF          : GBq/GWh
%   Emissions   : GBq
%
% Assumptions and limitations:
%   Organic 14C emissions are used as a proxy for 14CH4.
%   Historical EF is assumed to be representative of missing years.
%   Group members share the same historical EF.
%   Both reported and ER-estimated historical emissions are retained
%   in the EF calibration.
%   Existing emission records are not overwritten.
%   EF-estimated emissions must not be used for further EF calibration.
%   Emission uncertainty and temporal disaggregation are deferred.
%   Inorganic and total 14C emissions are not estimated.
%
% Dependencies:
%   reconcile_temporal_emissions.m
%   audit_reactor_EF.m
%   audit_EF_patch_requirements.m
%   audit_historical_EF_methods.m

clc
clear
close all

%% Load processed data

project = currentProject;

processedDir = fullfile(project.RootFolder, ...
    'data', 'processed');

inventory = load(fullfile(processedDir, ...
    'gaseous_emissions_reconciled.mat'));

load(fullfile(processedDir, ...
    'reactor_EF.mat'), 'reactorEF');

load(fullfile(processedDir, ...
    'EF_patch_requirements.mat'), 'missingEF');

load(fullfile(processedDir, ...
    'reactor_matching_final.mat'), 'reactorMap');

%% Define patch parameters

startYear = 2010;
endYear = 2023;

targetTypes = ["PWR","BWR","VVER"];

historicalMethods = [
    "historical_individual_EF"
    "historical_group_EF"
    ];

GWh_per_GWyr = 8760;

%% Select historical EF patching candidates

idx = ismember(missingEF.EF_method, ...
    historicalMethods) ...
    & missingEF.Year >= startYear ...
    & missingEF.Year <= endYear;

H = missingEF(idx,:);

n = height(H);

fprintf('\nHistorical EF patching: %d-%d\n\n', ...
    startYear, endYear);

fprintf('Recipient reactors    : %d\n', ...
    numel(unique(H.ReactorID)));

fprintf('Missing reactor-years : %d\n', n);

assert(all(isfinite(H.Electricity_supplied_GWh) ...
    & H.Electricity_supplied_GWh > 0), ...
    'Invalid electricity production in patch candidates.');

assert(all(ismember(H.ReactorType,targetTypes)), ...
    'Unexpected reactor type in historical patch.');

assert(~any(H.AmbiguousHistoricalEF), ...
    'Ambiguous historical EF donor detected.');

%% Match historical EF donors

[found, loc] = ismember( ...
    H.HistoricalDonorID, reactorEF.ReportingID);

assert(all(found), ...
    'Historical EF donor not found.');

assert(numel(unique(reactorEF.ReportingID)) ...
    == height(reactorEF), ...
    'Duplicate historical EF donor identifiers.');

D = reactorEF(loc,:);

assert(all(D.ReactorType == H.ReactorType), ...
    'Reactor type mismatch between recipient and donor.');

assert(all(D.Country == H.Country), ...
    'Country mismatch between recipient and donor.');

assert(all(isfinite(D.EF_weighted) ...
    & D.EF_weighted >= 0), ...
    'Invalid historical EF.');

%% Verify historical donor mapping

map = unique(reactorMap(:, ...
    {'ReportingID','ReactorID'}));

mapKey = map.ReportingID + "::" + map.ReactorID;

historicalKey = H.HistoricalDonorID ...
    + "::" + H.ReactorID;

assert(all(ismember(historicalKey,mapKey)), ...
    'Historical donor does not map to recipient reactor.');

%% Verify individual and group classifications

for i = 1:n

    nMembers = sum( ...
        map.ReportingID == H.HistoricalDonorID(i));

    if H.EF_method(i) == "historical_individual_EF"

        assert(nMembers == 1, ...
            'Individual donor maps to multiple reactors.');

    elseif H.EF_method(i) == "historical_group_EF"

        assert(nMembers > 1, ...
            'Grouped donor does not map to multiple reactors.');

    end

end

%% Verify no overlap with existing emission records

% Expand existing reporting entities into individual reactors
% to ensure that no reactor-year is already constrained.

A = inventory.emissions;

A = A(A.Year >= startYear ...
    & A.Year <= endYear ...
    & ismember(A.ReactorType,targetTypes),:);

A.ReportingID = A.Country + "::" + A.Reactor;

existing = unique(A(:,{'ReportingID','Year'}));

assert(all(ismember(existing.ReportingID,map.ReportingID)), ...
    'Existing emission record lacks reactor mapping.');

existing = innerjoin(existing,map, ...
    'Keys','ReportingID');

existingKey = unique(existing.ReactorID ...
    + "::" + string(existing.Year));

patchKey = H.ReactorID + "::" + string(H.Year);

assert(numel(unique(patchKey)) == n, ...
    'Duplicate historical EF patch candidates.');

assert(~any(ismember(patchKey,existingKey)), ...
    'Historical EF patch overlaps existing emission records.');

%% Construct historical EF patch table

historicalEFPatches = H(:,{
    'Country'
    'Site'
    'ReactorType'
    'ReactorID'
    'Latitude'
    'Longitude'
    'Year'
    'Electricity_supplied_GWh'
    'EF_method'
    'HistoricalDonorID'
    'HistoricalDonorName'
    'N_historical_group_members'
    });

%% Assign electricity-weighted historical EF

historicalEFPatches.EF_used_GBq_per_GWh = ...
    D.EF_weighted;

historicalEFPatches.EF_used_GBq_per_GWyr = ...
    D.EF_weighted .* GWh_per_GWyr;

historicalEFPatches.EF_statistic = ...
    repmat("electricity_weighted_mean",n,1);

%% Retain historical EF donor information

historicalEFPatches.N_donor_years = ...
    D.N_years;

historicalEFPatches.N_reported_donor_years = ...
    D.N_reported;

historicalEFPatches.N_ER_estimated_donor_years = ...
    D.N_ER_estimated;

historicalEFPatches.Donor_org_GBq = ...
    D.Total_org_GBq;

historicalEFPatches.Donor_electricity_GWh = ...
    D.Total_electricity_GWh;

%% Verify weighted EF calculation

EF_check = ...
    D.Total_org_GBq ./ D.Total_electricity_GWh;

assert(all(abs(EF_check - D.EF_weighted) < 1e-12), ...
    'Historical weighted EF calculation inconsistent.');

%% Estimate annual organic 14C emissions

historicalEFPatches.C14_org_GBq = ...
    historicalEFPatches.EF_used_GBq_per_GWh ...
    .* historicalEFPatches.Electricity_supplied_GWh;

%% Assign emission metadata

historicalEFPatches.Resolution = ...
    repmat("annual",n,1);

historicalEFPatches.EmissionSource = ...
    repmat("EF_estimated",n,1);

historicalEFPatches.C14_inorg_GBq = nan(n,1);

historicalEFPatches.C14_tot_GBq = nan(n,1);

% Uncertainty will be evaluated separately.

historicalEFPatches.C14_org_est_SD_GBq = nan(n,1);

%% Verify estimated emissions

assert(all(isfinite(historicalEFPatches.C14_org_GBq) ...
    & historicalEFPatches.C14_org_GBq >= 0), ...
    'Invalid historical EF emission estimates.');

%% Identify remaining EF patch requirements

% Remove successfully patched reactor-years from the
% missing EF table.

missingKey = missingEF.ReactorID ...
    + "::" + string(missingEF.Year);

remainingEF = missingEF( ...
    ~ismember(missingKey,patchKey),:);

assert(height(remainingEF) + height(historicalEFPatches) ...
    == height(missingEF), ...
    'Reactor-year accounting inconsistent.');

assert(~any(ismember(remainingEF.EF_method, ...
    historicalMethods)), ...
    'Historical EF requirements remain unresolved.');

%% Summarize historical EF patches

historicalEFSummary = summarizePatches( ...
    historicalEFPatches, {'EF_method'});

historicalEFTypeSummary = summarizePatches( ...
    historicalEFPatches, {'ReactorType'});

historicalEFCountrySummary = summarizePatches( ...
    historicalEFPatches, {'Country','ReactorType'});

historicalEFYearSummary = summarizePatches( ...
    historicalEFPatches, {'Year','ReactorType'});

%% Summarize remaining EF requirements

[G, remainingEFSummary] = findgroups( ...
    remainingEF(:,{'EF_method','ReactorType'}));

remainingEFSummary.N_reactors = splitapply( ...
    @(x) numel(unique(x)), remainingEF.ReactorID,G);

remainingEFSummary.N_reactor_years = splitapply( ...
    @numel,remainingEF.Year,G);

remainingEFSummary.Electricity_TWh = splitapply( ...
    @sum,remainingEF.Electricity_supplied_GWh,G) ...
    ./ 1000;

%% Verify electricity accounting

originalElectricity = sum( ...
    missingEF.Electricity_supplied_GWh);

patchedElectricity = sum( ...
    historicalEFPatches.Electricity_supplied_GWh);

remainingElectricity = sum( ...
    remainingEF.Electricity_supplied_GWh);

assert(abs(originalElectricity ...
    - patchedElectricity ...
    - remainingElectricity) < 1e-6, ...
    'Electricity accounting inconsistent.');

%% Calculate total estimated historical emissions

totalHistorical_GBq = sum( ...
    historicalEFPatches.C14_org_GBq);

%% Display patching results

fprintf('\nHistorical EF patches by method:\n\n');

disp(historicalEFSummary);

fprintf('\nHistorical EF patches by reactor type:\n\n');

disp(historicalEFTypeSummary);

fprintf('\nHistorical EF patches by country:\n\n');

disp(historicalEFCountrySummary);

fprintf('\nHistorical EF patches by year and type:\n\n');

disp(historicalEFYearSummary);

fprintf('\nRemaining EF requirements:\n\n');

disp(remainingEFSummary);

%% Display final accounting

fprintf('\nHistorical EF patching summary:\n\n');

fprintf('Original missing reactor-years : %d\n', ...
    height(missingEF));

fprintf('Historically patched years     : %d\n', ...
    height(historicalEFPatches));

fprintf('Remaining missing years        : %d\n', ...
    height(remainingEF));

fprintf('Historical donor entities      : %d\n', ...
    numel(unique(historicalEFPatches.HistoricalDonorID)));

fprintf('Patched electricity            : %.4f TWh\n', ...
    patchedElectricity/1000);

fprintf('Estimated organic emissions     : %.4f TBq\n', ...
    totalHistorical_GBq/1000);

fprintf('Mean annual addition            : %.4f TBq/yr\n', ...
    totalHistorical_GBq/1000/(endYear-startYear+1));

fprintf('Remaining electricity           : %.4f TWh\n', ...
    remainingElectricity/1000);

%% Save updated inventory

% Preserve all existing reconciled emission records and logs.
% Historical EF patches are stored separately because they
% represent individual reactor-years rather than the original
% emission reporting entities.

inventory.historicalEFPatches = historicalEFPatches;

inventory.remainingEF = remainingEF;

inventory.historicalEFSummary = historicalEFSummary;

inventory.historicalEFTypeSummary = ...
    historicalEFTypeSummary;

inventory.historicalEFCountrySummary = ...
    historicalEFCountrySummary;

inventory.historicalEFYearSummary = ...
    historicalEFYearSummary;

inventory.remainingEFSummary = remainingEFSummary;

inventory.totalHistorical_GBq = totalHistorical_GBq;

inventory.historicalEFStatistic = ...
    "electricity_weighted_mean";

save(fullfile(processedDir, ...
    'gaseous_emissions_historical_EF.mat'), ...
    '-struct','inventory');

fprintf('\nHistorical EF patching completed and saved.\n');

%% Local function: Summarize historical EF patches

function S = summarizePatches(T,groupVars)

    [G,S] = findgroups(T(:,groupVars));

    S.N_reactors = splitapply( ...
        @(x) numel(unique(x)),T.ReactorID,G);

    S.N_reactor_years = splitapply( ...
        @numel,T.Year,G);

    S.N_donors = splitapply( ...
        @(x) numel(unique(x)),T.HistoricalDonorID,G);

    S.Electricity_TWh = splitapply( ...
        @sum,T.Electricity_supplied_GWh,G) ./ 1000;

    S.Org_GBq = splitapply( ...
        @sum,T.C14_org_GBq,G);

    S.Org_TBq = S.Org_GBq ./ 1000;

    S.EF_GBq_per_GWyr = ...
        S.Org_GBq ./ (S.Electricity_TWh .* 1000) ...
        .* 8760;

end