%% Description
% Export the merged 2010-2023 nuclear organic 14C emission
% inventory to a human-readable Excel workbook.
%
% Input:
%   data/processed/gaseous_emissions_merged.mat
%
% Output:
%   output/nuclear_14CH4_inventory_2010_2023.xlsx
%
% Units:
%   Emissions : GBq
%   ER        : dimensionless
%   EF        : GBq/GWyr
%
% Assumptions and limitations:
%   Organic 14C emissions are used as a proxy for 14CH4.
%   Grouped reactors and original temporal resolutions
%   are preserved.
%   PHWR emissions are excluded and remain unconstrained.
%   No emissions are modified during export.
%
% Dependencies:
%   merge_historical_inventory.m

clc
clear
close all

%% Load merged inventory

project = currentProject;

processedDir = fullfile(project.RootFolder, ...
    'data','processed');

outputDir = fullfile(project.RootFolder,'output');

if ~isfolder(outputDir)
    mkdir(outputDir);
end

load(fullfile(processedDir, ...
    'gaseous_emissions_merged.mat'), ...
    'mergedEmissions','methodSummary', ...
    'totalInventory_GBq');

%% Define output filename

filename = fullfile(outputDir, ...
    'nuclear_14CH4_inventory_2010_2023.xlsx');

%% Prepare human-readable inventory

T = mergedEmissions(:,{
    'Country'
    'Reactor'
    'ReactorType'
    'Year'
    'Month'
    'Week'
    'Resolution'
    'C14_org_GBq'
    'EmissionMethod'
    'EmissionProvenance'
    'ER_used'
    'EF_used_GBq_per_GWyr'
    'N_reactors'
    });

T = sortrows(T,{
    'Country'
    'Reactor'
    'Year'
    'Month'
    'Week'
    });

%% Prepare annual summary

[G,annualSummary] = findgroups(T(:,{
    'Year'
    'Country'
    'ReactorType'
    'EmissionMethod'
    }));

annualSummary.C14_org_GBq = splitapply( ...
    @sum,T.C14_org_GBq,G);

annualSummary = sortrows(annualSummary,{
    'Country'
    'ReactorType'
    'Year'
    'EmissionMethod'
    });

%% Prepare method summary

methodSummary = methodSummary(:,{
    'EmissionMethod'
    'N_records'
    'Org_GBq'
    'Org_TBq'
    'MeanAnnual_TBq'
    'Contribution_pct'
    });

%% Prepare metadata worksheet

metadata = table([
    "Inventory period"
    "C14_org_GBq"
    "Year"
    "Month"
    "Week"
    "Resolution"
    "EmissionMethod"
    "EmissionProvenance"
    "ER_used"
    "EF_used_GBq_per_GWyr"
    "N_reactors"
    "reported"
    "historical_ER"
    "country_ER"
    "global_ER"
    "historical_EF"
    "country_EF"
    "global_EF"
    "Global ER calibration"
    "Global EF calibration"
    "EF weighting"
    "Country EF eligibility"
    "Slovenia correction"
    "Explicit zero emissions"
    "China mixed-reactor exception"
    "PHWR"
    "Spatial resolution"
    "Temporal resolution"
    "Missing values"
    "Electricity data source"
    "Discharge data source"
    ],[
    "2010-2023 inclusive"
    "Organic radiocarbon activity during reporting period (GBq)"
    "Original reporting year"
    "Original reporting month, where applicable"
    "Original reporting week, where applicable"
    "Annual, quarterly, monthly or weekly"
    "Standardized emission estimation method"
    "Detailed reconstruction or correction method"
    "Organic fraction used for ER reconstruction"
    "Electricity-normalized emission factor (GBq/GWyr)"
    "Number of physical reactors represented by the record"
    "Reported organic emissions, corrected records or explicit total zero"
    "Reconstructed using historical reporting-entity ER"
    "Reconstructed using country-specific ER"
    "Reconstructed using global reactor-type ER"
    "Estimated using historical emission factor"
    "Estimated using country-specific emission factor"
    "Estimated using global reactor-type emission factor"
    "Reactor-count-weighted mean, excluding USA"
    "Full donor population, excluding USA"
    "Electricity-weighted mean; 8760 GWh per GWyr"
    "Minimum three independent donor units"
    "Hypothesized organic-inorganic emission swap at Krsko"
    "Reported zero total implies zero organic emissions"
    "Seven Qinshan-Fangjiashan PWR units estimated using Chinese country EF"
    "Excluded; emissions remain unconstrained, not assumed zero"
    "Original reporting entities; grouped emissions not disaggregated"
    "Original reporting resolution retained"
    "Blank cells indicate unavailable or non-applicable values"
    "https://doi.org/10.5281/zenodo.14535156"
    "https://doi.org/10.5281/zenodo.15034662"
    ],'VariableNames',{'Field','Description'});

%% Verify activity conservation

assert(abs(sum(T.C14_org_GBq) ...
    - totalInventory_GBq) < 1e-6, ...
    'Inventory activity inconsistent.');

assert(abs(sum(annualSummary.C14_org_GBq) ...
    - totalInventory_GBq) < 1e-6, ...
    'Annual summary activity inconsistent.');

assert(abs(sum(methodSummary.Org_GBq) ...
    - totalInventory_GBq) < 1e-6, ...
    'Method summary activity inconsistent.');

%% Export Excel workbook

% Replace previous export, if present.

if isfile(filename)
    delete(filename);
end

writetable(T,filename, ...
    'Sheet','Inventory');

writetable(annualSummary,filename, ...
    'Sheet','Annual summary');

writetable(methodSummary,filename, ...
    'Sheet','Method summary');

writetable(metadata,filename, ...
    'Sheet','Metadata');

%% Verify exported inventory

exported = readtable(filename, ...
    'Sheet','Inventory');

assert(height(exported) == height(T), ...
    'Exported record count inconsistent.');

assert(abs(sum(exported.C14_org_GBq) ...
    - totalInventory_GBq) < 1e-6, ...
    'Exported activity inconsistent.');

%% Display export summary

fprintf('\nHistorical inventory exported successfully.\n\n');

fprintf('Inventory records    : %d\n',height(T));

fprintf('Cumulative emissions : %.4f TBq\n', ...
    totalInventory_GBq/1000);

fprintf('Annual mean          : %.4f TBq/yr\n', ...
    totalInventory_GBq/1000/14);

fprintf('\nOutput file:\n%s\n',filename);