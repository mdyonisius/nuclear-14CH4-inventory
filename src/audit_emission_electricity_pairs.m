%% Description
% Identify annual organic radiocarbon emission records with
% corresponding annual nuclear electricity production data.
%
% The purpose of this audit is to establish the available donor
% population for subsequent electricity-based emission factor
% (EF) calibration.
%
% The emission factor is defined as:
%
%   EF = C14_org / Electricity_supplied
%
% Methodology:
%   1. Load the temporally reconciled gaseous emission inventory,
%      patched electricity production inventory, and reactor crosswalk.
%
%   2. Aggregate organic emissions to annual totals while preserving
%      the original reporting entities.
%
%   3. Match each reporting entity to its corresponding individual
%      reactors using the established reactor crosswalk.
%
%   4. Sum annual electricity production across all individual
%      reactors represented by each emission reporting entity.
%
%   5. Distinguish reported organic emissions, corrected Slovenian
%      emissions, ER-estimated emissions, and zero-total patches.
%
%   6. Distinguish original and estimated electricity production.
%
%   7. Identify reporting entity-years with positive, zero,
%      missing, or incomplete electricity production data.
%
%   8. Summarize potential EF donors by country, reactor type,
%      emission provenance, and electricity availability.
%
% Input:
%   data/processed/gaseous_emissions_reconciled.mat
%   data/processed/electricity_production_patched.mat
%   data/processed/reactor_matching_final.mat
%
% Output:
%   data/processed/emission_electricity_pairs.mat
%
%   annualPairs      : Annual emission and electricity pairs.
%   pairSummary      : Electricity availability by country and type.
%   donorSummary     : Potential EF donors by emission provenance.
%   zeroPowerRecords : Records with zero electricity production.
%   missingPowerRecords : Records with incomplete electricity data.
%
% Units:
%   Annual organic emissions : GBq per reporting year.
%   Annual electricity       : GWh per calendar year.
%   Future emission factor   : GBq/GWh.
%
% Assumptions and limitations:
%   Organic 14C emissions are used as a proxy for 14CH4 emissions.
%
%   Grouped emission records remain grouped and are matched to
%   the combined electricity production of their member reactors.
%
%   Missing electricity records are not interpreted as zero.
%
%   Electricity production must be available for all members
%   of a reporting group to establish a complete emission-power pair.
%
%   Positive emissions during years with zero electricity production
%   may represent shutdown or decommissioning emissions.
%   These are retained in the inventory but cannot constrain EF.
%
%   ER-estimated emissions are identified separately because
%   they are not independent measurements of organic emissions.
%
%   Annual aggregation uses the original reporting year.
%   Exact Hungarian weekly calendar boundaries are deferred
%   until daily temporal allocation.
%
%   HWGCR records are retained for completeness but are not
%   expected to provide electricity-based EF constraints.
%
%   The mixed PWR-PHWR Qinshan reporting group remains excluded.
%
%   No emission factors are calculated.
%   No emission or electricity values are modified.
%   No missing emissions are estimated.
%
% Dependencies:
%   reconcile_temporal_emissions.m
%   patch_electricity.m
%   match_reactors_manual.m

clc
clear
close all

%% Load processed data

project = currentProject;
rootDir = project.RootFolder;

processedDir = fullfile(rootDir, 'data', 'processed');

load(fullfile(processedDir, ...
    'gaseous_emissions_reconciled.mat'), 'emissions');

load(fullfile(processedDir, ...
    'electricity_production_patched.mat'), 'electricity');

load(fullfile(processedDir, ...
    'reactor_matching_final.mat'), 'reactorMap');

%% Define audit parameters

startYear = 2010;

targetTypes = ["PWR"; "BWR"; "VVER"; "HWGCR"];

%% Select target emission records

T = emissions( ...
    emissions.Year >= startYear ...
    & ismember(emissions.ReactorType, targetTypes),:);

assert(all(isfinite(T.C14_org_GBq) ...
    & T.C14_org_GBq >= 0), ...
    'Missing or invalid organic emissions detected.');

%% Classify organic emission provenance

T.OrgSource = T.ER_method;

% Existing organic emission values

idx = T.ER_method == "not_applied";

T.OrgSource(idx) = "reported";

% Previously corrected Slovenian speciation
% Distinguish the correction from ER-based gap filling.

idx = T.OrgSource == "reported" ...
    & T.Country == "Slovenia" ...
    & T.Reactor == "Krsko" ...
    & isfinite(T.C14_inorg_GBq) ...
    & T.C14_inorg_GBq >= 0;

T.OrgSource(idx) = "Slovenia_corrected";

% Identify ER-based organic emission estimates

T.IsERestimated = ismember(T.ER_method, [
    "historical_ER"
    "country_ER"
    "global_calc_ER"
    "historical_ER_inorg"
    "country_ER_inorg"
    "global_calc_ER_inorg"
    ]);

%% Aggregate organic emissions to annual totals

[G, annualPairs] = findgroups(T(:, ...
    {'Country','Reactor','ReactorType', ...
    'ReportingID','Year'}));

annualPairs.Annual_org_GBq = splitapply( ...
    @sum, T.C14_org_GBq, G);

annualPairs.N_emission_records = splitapply( ...
    @numel, T.Year, G);

annualPairs.Resolution = splitapply( ...
    @(x) strjoin(unique(x), " | "), ...
    T.Resolution, G);

%% Summarize emission provenance

annualPairs.N_reported = splitapply( ...
    @sum, T.OrgSource == "reported", G);

annualPairs.N_Slovenia_corrected = splitapply( ...
    @sum, T.OrgSource == "Slovenia_corrected", G);

annualPairs.N_ER_estimated = splitapply( ...
    @sum, T.IsERestimated, G);

annualPairs.N_zero_total = splitapply( ...
    @sum, T.OrgSource == "zero_total", G);

annualPairs.OrgSource = splitapply( ...
    @(x) strjoin(unique(x), " | "), ...
    T.OrgSource, G);

%% Calculate annual ER-estimated activity contribution

annualPairs.ER_estimated_org_GBq = splitapply( ...
    @sum, ...
    T.C14_org_GBq .* T.IsERestimated, G);

annualPairs.ER_estimated_fraction = ...
    nan(height(annualPairs),1);

idx = annualPairs.Annual_org_GBq > 0;

annualPairs.ER_estimated_fraction(idx) = ...
    annualPairs.ER_estimated_org_GBq(idx) ...
    ./ annualPairs.Annual_org_GBq(idx);

%% Classify annual emission provenance

n = height(annualPairs);

annualPairs.Provenance = repmat("mixed", n, 1);

idx = annualPairs.N_reported ...
    == annualPairs.N_emission_records;

annualPairs.Provenance(idx) = "reported";

idx = annualPairs.N_Slovenia_corrected ...
    == annualPairs.N_emission_records;

annualPairs.Provenance(idx) = "Slovenia_corrected";

idx = annualPairs.N_ER_estimated ...
    == annualPairs.N_emission_records;

annualPairs.Provenance(idx) = "ER_estimated";

idx = annualPairs.N_zero_total ...
    == annualPairs.N_emission_records;

annualPairs.Provenance(idx) = "zero_total";

%% Verify annual aggregation conserves emitted activity

originalActivity = sum(T.C14_org_GBq);

annualActivity = sum(annualPairs.Annual_org_GBq);

assert(abs(originalActivity - annualActivity) < 1e-8, ...
    'Annual aggregation does not conserve emitted activity.');

%% Prepare electricity production inventory

electricity.ReactorID = electricity.Country ...
    + "::" + electricity.Site;

E = electricity( ...
    electricity.Year >= startYear ...
    & electricity.Year <= max(T.Year) ...
    & ismember(electricity.ReactorType, targetTypes),:);

%% Verify unique electricity records

electricityKey = E.ReactorID ...
    + "::" + string(E.Year);

assert(numel(unique(electricityKey)) == height(E), ...
    'Duplicate reactor-year electricity records detected.');

%% Prepare reactor crosswalk

map = unique(reactorMap(:, ...
    {'ReportingID','ReactorID'}));

assert(all(ismember(annualPairs.ReportingID, ...
    map.ReportingID)), ...
    'One or more emission reporting entities lack mappings.');

%% Initialize electricity matching variables

annualPairs.N_reactors = zeros(n,1);

annualPairs.N_power_records = zeros(n,1);

annualPairs.N_missing_power = zeros(n,1);

annualPairs.N_invalid_power = zeros(n,1);

annualPairs.N_generating = zeros(n,1);

annualPairs.N_zero_generation = zeros(n,1);

annualPairs.N_power_original = zeros(n,1);

annualPairs.N_power_estimated = zeros(n,1);

annualPairs.N_power_other = zeros(n,1);

annualPairs.Electricity_GWh = nan(n,1);

annualPairs.KnownElectricity_GWh = nan(n,1);

annualPairs.PowerStatus = strings(n,1);

annualPairs.ReactorIDs = cell(n,1);

annualPairs.MissingReactorIDs = cell(n,1);

%% Match annual emissions with electricity production

for i = 1:n

    %% Identify individual reactors

    reportingID = annualPairs.ReportingID(i);

    yr = annualPairs.Year(i);

    ids = unique(map.ReactorID( ...
        map.ReportingID == reportingID));

    annualPairs.ReactorIDs{i} = ids;

    annualPairs.N_reactors(i) = numel(ids);

    %% Identify corresponding electricity records

    keys = ids + "::" + string(yr);

    [found, loc] = ismember(keys, electricityKey);

    P = E(loc(found),:);

    annualPairs.N_power_records(i) = sum(found);

    annualPairs.N_missing_power(i) = sum(~found);

    annualPairs.MissingReactorIDs{i} = ids(~found);

    %% Validate electricity production values

    power = P.Electricity_supplied_GWh;

    valid = isfinite(power) & power >= 0;

    annualPairs.N_invalid_power(i) = sum(~valid);

    annualPairs.N_generating(i) = ...
        sum(valid & power > 0);

    annualPairs.N_zero_generation(i) = ...
        sum(valid & power == 0);

    %% Identify electricity provenance

    flags = string(P.DataFlag);

    annualPairs.N_power_original(i) = ...
        sum(valid & flags == "O");

    annualPairs.N_power_estimated(i) = ...
        sum(valid & flags == "E");

    annualPairs.N_power_other(i) = ...
        sum(valid & ~ismember(flags, ["O","E"]));

    %% Sum available electricity production

    if any(valid)

        annualPairs.KnownElectricity_GWh(i) = ...
            sum(power(valid));

    end

    %% Classify electricity availability

    if ~any(found)

        annualPairs.PowerStatus(i) = ...
            "no_electricity_records";

    elseif any(~valid)

        annualPairs.PowerStatus(i) = ...
            "invalid_electricity";

    elseif any(~found)

        annualPairs.PowerStatus(i) = ...
            "incomplete_group_electricity";

    else

        % All individual reactor electricity records are available.

        annualPairs.Electricity_GWh(i) = sum(power);

        if annualPairs.Electricity_GWh(i) > 0

            annualPairs.PowerStatus(i) = ...
                "positive_electricity";

        else

            annualPairs.PowerStatus(i) = ...
                "zero_electricity";

        end

    end

end

%% Identify potential EF donor records

annualPairs.HasPositiveElectricity = ...
    annualPairs.PowerStatus == "positive_electricity";

annualPairs.PositiveOrganic = ...
    annualPairs.Annual_org_GBq > 0;

annualPairs.PotentialEFDonor = ...
    annualPairs.HasPositiveElectricity ...
    & ismember(annualPairs.ReactorType, ...
    ["PWR","BWR","VVER"]);

%% Summarize electricity availability

[G, pairSummary] = findgroups(annualPairs(:, ...
    {'Country','ReactorType','PowerStatus'}));

pairSummary.N_entity_years = splitapply( ...
    @numel, annualPairs.Year, G);

pairSummary.N_entities = splitapply( ...
    @(x) numel(unique(x)), ...
    annualPairs.ReportingID, G);

pairSummary.Organic_GBq = splitapply( ...
    @sum, annualPairs.Annual_org_GBq, G);

fprintf('\nElectricity availability by country:\n\n');

disp(pairSummary);

%% Summarize potential EF donors

D = annualPairs(annualPairs.PotentialEFDonor,:);

[G, donorSummary] = findgroups(D(:, ...
    {'ReactorType','Provenance'}));

donorSummary.N_entity_years = splitapply( ...
    @numel, D.Year, G);

donorSummary.N_entities = splitapply( ...
    @(x) numel(unique(x)), D.ReportingID, G);

donorSummary.N_countries = splitapply( ...
    @(x) numel(unique(x)), D.Country, G);

donorSummary.N_positive_org = splitapply( ...
    @sum, D.Annual_org_GBq > 0, G);

donorSummary.N_zero_org = splitapply( ...
    @sum, D.Annual_org_GBq == 0, G);

donorSummary.N_estimated_power = splitapply( ...
    @sum, D.N_power_estimated > 0, G);

donorSummary.Organic_GBq = splitapply( ...
    @sum, D.Annual_org_GBq, G);

donorSummary.Electricity_GWh = splitapply( ...
    @sum, D.Electricity_GWh, G);

fprintf('\nPotential EF donors by emission provenance:\n\n');

disp(donorSummary);

%% Identify zero-electricity emission records

zeroPowerRecords = annualPairs( ...
    annualPairs.PowerStatus == "zero_electricity",:);

fprintf('\nZero-electricity records:\n\n');

fprintf('Total entity-years          : %d\n', ...
    height(zeroPowerRecords));

fprintf('Positive organic emissions  : %d\n', ...
    sum(zeroPowerRecords.Annual_org_GBq > 0));

fprintf('Zero organic emissions      : %d\n', ...
    sum(zeroPowerRecords.Annual_org_GBq == 0));

fprintf('Total organic emissions     : %.4f GBq\n', ...
    sum(zeroPowerRecords.Annual_org_GBq));

%% Identify missing or incomplete electricity records

missingPowerRecords = annualPairs( ...
    ismember(annualPairs.PowerStatus, [
    "no_electricity_records"
    "incomplete_group_electricity"
    "invalid_electricity"
    ]),:);

fprintf('\nMissing or incomplete electricity records:\n\n');

disp(missingPowerRecords(:, {
    'Country','Reactor','ReactorType','Year', ...
    'Annual_org_GBq','N_reactors', ...
    'N_power_records','N_missing_power', ...
    'KnownElectricity_GWh','PowerStatus'}));

%% Identify reported zero emissions during electricity generation

zeroOrganicRecords = annualPairs( ...
    annualPairs.HasPositiveElectricity ...
    & annualPairs.Annual_org_GBq == 0,:);

fprintf('\nZero organic emissions with positive electricity:\n\n');

if ~isempty(zeroOrganicRecords)

    disp(groupsummary(zeroOrganicRecords, ...
        {'Country','ReactorType','Provenance'}));

end

%% Display overall audit summary

fprintf('\nEmission-electricity pairing audit:\n\n');

fprintf('Reconciled emission records       : %d\n', ...
    height(T));

fprintf('Annual emission entity-years      : %d\n', ...
    height(annualPairs));

fprintf('Positive electricity production   : %d\n', ...
    sum(annualPairs.HasPositiveElectricity));

fprintf('Zero electricity production       : %d\n', ...
    height(zeroPowerRecords));

fprintf('Missing or incomplete electricity : %d\n', ...
    height(missingPowerRecords));

fprintf('Potential EF donor entity-years   : %d\n', ...
    sum(annualPairs.PotentialEFDonor));

fprintf('Donors with reported organic      : %d\n', ...
    sum(D.Provenance == "reported"));

fprintf('Donors with Slovenia correction   : %d\n', ...
    sum(D.Provenance == "Slovenia_corrected"));

fprintf('Donors with ER-estimated organic  : %d\n', ...
    sum(D.Provenance == "ER_estimated"));

fprintf('Donors with mixed provenance      : %d\n', ...
    sum(D.Provenance == "mixed"));

fprintf('Donors with zero-total patch      : %d\n', ...
    sum(D.Provenance == "zero_total"));

fprintf('\nAnnual aggregation activity check:\n');

fprintf('Original activity : %.8f GBq\n', ...
    originalActivity);

fprintf('Annual activity   : %.8f GBq\n', ...
    annualActivity);

%% Save audit results

save(fullfile(processedDir, ...
    'emission_electricity_pairs.mat'), ...
    'annualPairs', ...
    'pairSummary', ...
    'donorSummary', ...
    'zeroPowerRecords', ...
    'missingPowerRecords', ...
    'zeroOrganicRecords');

fprintf('\nEmission-electricity pairing audit saved.\n');