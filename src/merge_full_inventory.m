%% Description
% Merge the reconstructed 2010-2023 historical nuclear
% 14CH4 emission inventory with the 2024-2025 projection.
%
% Preserve all emission records, estimation methods,
% geographical coordinates and source metadata.
%
% Input:
%   data/processed/gaseous_emissions_merged_patched.mat
%   data/processed/gaseous_emissions_forward.mat
%
% Output:
%   data/processed/gaseous_emissions_full.mat
%
% Units:
%   Emissions   : GBq per reporting period
%   Electricity : GWh
%   EF          : GBq/GWh and GBq/GWyr
%
% Assumptions and limitations:
%   Organic 14C emissions are used as a proxy for 14CH4.
%   Historical emissions retain their original resolution.
%   Forward emissions are annual EF-based estimates.
%   Residual emissions from non-generating reactors are
%   not projected in 2024-2025.
%   PHWR emissions remain unconstrained.
%   No spatial grid or daily temporal allocation is imposed.
%
% Dependencies:
%   patch_pevek_coordinates.m
%   project_emissions_2024_2025.m

clc
clear
close all

%% Load processed inventories

project = currentProject;

processedDir = fullfile(project.RootFolder, ...
    'data','processed');

H = load(fullfile(processedDir, ...
    'gaseous_emissions_merged_patched.mat'));

F = load(fullfile(processedDir, ...
    'gaseous_emissions_forward.mat'));

historicalEmissions = H.mergedEmissions;

forwardEmissions = F.forwardEmissions;

%% Define inventory periods

historicalYears = (2010:2023)';

forwardYears = (2024:2025)';

years = (2010:2025)';

%% Define emission methods

historicalMethods = [
    "reported"
    "historical_ER"
    "country_ER"
    "global_ER"
    "historical_EF"
    "country_EF"
    "global_EF"
    ];

forwardMethods = [
    "effective_individual_EF"
    "effective_group_EF"
    "effective_sister_EF"
    ];

emissionMethods = [
    historicalMethods
    forwardMethods
    ];

%% Verify table compatibility

assert(isequal( ...
    historicalEmissions.Properties.VariableNames, ...
    forwardEmissions.Properties.VariableNames), ...
    'Historical and forward table structures differ.');

%% Verify inventory periods

assert(isequal( ...
    unique(historicalEmissions.Year),historicalYears), ...
    'Incomplete or invalid historical period.');

assert(isequal( ...
    unique(forwardEmissions.Year),forwardYears), ...
    'Incomplete or invalid forward period.');

assert(all(ismember( ...
    historicalEmissions.EmissionMethod,historicalMethods)), ...
    'Unexpected historical emission method.');

assert(all(ismember( ...
    forwardEmissions.EmissionMethod,forwardMethods)), ...
    'Unexpected forward emission method.');

%% Verify forward reactor-year uniqueness

forwardKeys = forwardEmissions.ReactorID ...
    + "::" + string(forwardEmissions.Year);

assert(numel(unique(forwardKeys)) ...
    == height(forwardEmissions), ...
    'Duplicate forward reactor-year records.');

%% Calculate original emission budgets

historicalTotal_GBq = ...
    sum(historicalEmissions.C14_org_GBq);

forwardTotal_GBq = ...
    sum(forwardEmissions.C14_org_GBq);

expectedTotal_GBq = ...
    historicalTotal_GBq + forwardTotal_GBq;

%% Merge historical and forward inventories

mergedEmissions = [
    historicalEmissions
    forwardEmissions
    ];

%% Identify historical and projected records

mergedEmissions.InventoryPeriod = [
    repmat("historical",height(historicalEmissions),1)
    repmat("projected",height(forwardEmissions),1)
    ];

%% Sort merged inventory

mergedEmissions = sortrows(mergedEmissions,{
    'Country'
    'ReactorType'
    'Reactor'
    'Year'
    'Month'
    'Week'
    });

M = mergedEmissions;

%% Verify merged inventory

assert(height(M) == ...
    height(historicalEmissions) + height(forwardEmissions), ...
    'Merged record count inconsistent.');

assert(all(isfinite(M.C14_org_GBq) ...
    & M.C14_org_GBq >= 0), ...
    'Invalid organic emissions.');

assert(isequal(unique(M.Year),years), ...
    'Incomplete merged inventory period.');

totalInventory_GBq = sum(M.C14_org_GBq);

assert(abs(totalInventory_GBq ...
    - expectedTotal_GBq) < 1e-6, ...
    'Merged emission activity inconsistent.');

%% Verify historical and projected record preservation

% Compare all original variables independently of row order.

originalVariables = ...
    historicalEmissions.Properties.VariableNames;

sortVariables = {
    'Country'
    'ReactorType'
    'Reactor'
    'Year'
    'Month'
    'Week'
    'SourceTable'
    'SourceRow'
    };

historicalCheck = M( ...
    M.InventoryPeriod == "historical",originalVariables);

forwardCheck = M( ...
    M.InventoryPeriod == "projected",originalVariables);

assert(isequaln( ...
    sortrows(historicalCheck,sortVariables), ...
    sortrows(historicalEmissions,sortVariables)), ...
    'Historical records modified during merging.');

assert(isequaln( ...
    sortrows(forwardCheck,sortVariables), ...
    sortrows(forwardEmissions,sortVariables)), ...
    'Forward records modified during merging.');

%% Summarize emissions by inventory period

[G,periodSummary] = findgroups( ...
    M(:,{'InventoryPeriod'}));

periodSummary.N_records = splitapply( ...
    @numel,M.C14_org_GBq,G);

periodSummary.Org_TBq = splitapply( ...
    @sum,M.C14_org_GBq,G)/1000;

periodSummary.Contribution_pct = ...
    100 .* periodSummary.Org_TBq ...
    ./ (totalInventory_GBq/1000);

fprintf('\nInventory period summary:\n\n');

disp(periodSummary);

%% Summarize emissions by estimation method

[G,methodSummary] = findgroups( ...
    M(:,{'EmissionMethod'}));

methodSummary.N_records = splitapply( ...
    @numel,M.C14_org_GBq,G);

methodSummary.Org_GBq = splitapply( ...
    @sum,M.C14_org_GBq,G);

methodSummary.Org_TBq = ...
    methodSummary.Org_GBq/1000;

methodSummary.Contribution_pct = ...
    100 .* methodSummary.Org_GBq ...
    ./ totalInventory_GBq;

% Arrange methods according to the estimation hierarchy.

[found,loc] = ismember(emissionMethods, ...
    methodSummary.EmissionMethod);

assert(all(found), ...
    'Missing emission estimation method.');

methodSummary = methodSummary(loc,:);

fprintf('\nEmission estimation method summary:\n\n');

disp(methodSummary);

%% Summarize temporal resolution

[G,resolutionSummary] = findgroups( ...
    M(:,{'Resolution'}));

resolutionSummary.N_records = splitapply( ...
    @numel,M.C14_org_GBq,G);

resolutionSummary.Org_TBq = splitapply( ...
    @sum,M.C14_org_GBq,G)/1000;

resolutionSummary.Contribution_pct = ...
    100 .* resolutionSummary.Org_TBq ...
    ./ (totalInventory_GBq/1000);

fprintf('\nTemporal resolution summary:\n\n');

disp(resolutionSummary);

%% Calculate annual emissions by reactor type

reactorTypes = [
    "PWR"
    "VVER"
    "BWR"
    "HWGCR"
    ];

A = zeros(numel(years),numel(reactorTypes));

for i = 1:numel(years)

    for j = 1:numel(reactorTypes)

        idx = M.Year == years(i) ...
            & M.ReactorType == reactorTypes(j);

        A(i,j) = sum(M.C14_org_GBq(idx))/1000;

    end

end

annualSummary = table( ...
    years,A(:,1),A(:,2),A(:,3),A(:,4),sum(A,2), ...
    'VariableNames',{
    'Year'
    'PWR_TBq'
    'VVER_TBq'
    'BWR_TBq'
    'HWGCR_TBq'
    'Total_TBq'
    });

annualSummary.InventoryPeriod = ...
    repmat("historical",numel(years),1);

annualSummary.InventoryPeriod(years >= 2024) = ...
    "projected";

fprintf('\nAnnual emission summary (TBq/yr):\n\n');

disp(annualSummary);

%% Calculate annual emissions by estimation method

B = zeros(numel(years),numel(emissionMethods));

for i = 1:numel(years)

    for j = 1:numel(emissionMethods)

        idx = M.Year == years(i) ...
            & M.EmissionMethod == emissionMethods(j);

        B(i,j) = sum(M.C14_org_GBq(idx))/1000;

    end

end

annualMethodSummary = array2table(B, ...
    'VariableNames',cellstr(emissionMethods));

annualMethodSummary = addvars( ...
    annualMethodSummary,years, ...
    'Before',1, ...
    'NewVariableNames','Year');

%% Verify all summary budgets

assert(abs(sum(A,'all') ...
    - totalInventory_GBq/1000) < 1e-8, ...
    'Annual reactor-type accounting inconsistent.');

assert(abs(sum(B,'all') ...
    - totalInventory_GBq/1000) < 1e-8, ...
    'Annual method accounting inconsistent.');

assert(all(abs(sum(A,2)-sum(B,2)) < 1e-8), ...
    'Annual emission summaries disagree.');

%% Preserve source metadata

% Keep historical and forward metadata separate to avoid
% confusing historical-only summaries with full inventory
% summaries.

historicalMetadata = rmfield(H,'mergedEmissions');

forwardMetadata = rmfield(F,'forwardEmissions');

coordinatePatchLog = H.coordinatePatchLog;

%% Save full inventory

save(fullfile(processedDir, ...
    'gaseous_emissions_full.mat'), ...
    'mergedEmissions', ...
    'historicalMetadata', ...
    'forwardMetadata', ...
    'coordinatePatchLog', ...
    'emissionMethods', ...
    'historicalMethods', ...
    'forwardMethods', ...
    'reactorTypes', ...
    'years', ...
    'historicalYears', ...
    'forwardYears', ...
    'periodSummary', ...
    'methodSummary', ...
    'resolutionSummary', ...
    'annualSummary', ...
    'annualMethodSummary', ...
    'historicalTotal_GBq', ...
    'forwardTotal_GBq', ...
    'totalInventory_GBq');

%% Display final summary

fprintf('\nFull inventory merge completed.\n\n');

fprintf('Inventory period       : %d-%d\n', ...
    min(years),max(years));

fprintf('Historical records     : %d\n', ...
    height(historicalEmissions));

fprintf('Projected records      : %d\n', ...
    height(forwardEmissions));

fprintf('Total inventory records: %d\n',height(M));

fprintf('Historical emissions   : %.6f TBq\n', ...
    historicalTotal_GBq/1000);

fprintf('Projected emissions    : %.6f TBq\n', ...
    forwardTotal_GBq/1000);

fprintf('Cumulative emissions   : %.6f TBq\n', ...
    totalInventory_GBq/1000);

fprintf('Mean annual emissions  : %.6f TBq/yr\n', ...
    totalInventory_GBq/1000/numel(years));

fprintf('Emission methods       : %d\n', ...
    numel(emissionMethods));

fprintf('\nFull inventory saved successfully.\n');