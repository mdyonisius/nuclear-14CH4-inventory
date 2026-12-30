%% Description
% Calculate global reactor-type-specific organic radiocarbon emission
% ratios (ER) and their associated temporal and between-reactor
% variability using the patched annual gaseous 14C emission inventory
% compiled by Laemmel et al.
%
% Scientific rationale:
%   Global ER values are required to estimate organic 14C emissions
%   from reactors that report total gaseous 14C emissions but lack
%   historical reactor-specific or country-specific speciation data.
%
%   ER is defined as:
%
%       ER = C14_org / (C14_org + C14_inorg)
%
%   The global ER estimates are derived independently for PWR,
%   BWR, and VVER reactors.
%
%   HWGCR is excluded from global ER calibration because no HWGCR
%   reporting entities currently require ER-based gap filling.
%   Reported HWGCR organic emissions are retained in the inventory.
%
% Methodology:
%   1. Load patched reactor-specific ER statistics derived from
%      original annual gaseous emission records from 2010 onward.
%
%   2. Exclude USA data by default because reported US speciation
%      ratios are predominantly based on theoretical estimates
%      rather than independently measured organic and inorganic
%      radiocarbon emissions.
%
%   3. Retain reporting entities with at least one valid annual ER.
%
%   4. Use the established reactor crosswalk to determine the number
%      of individual reactors represented by each reporting entity.
%
%   5. Calculate global mean ER using reactor-number weighting.
%      Each individual reactor receives equal statistical weight,
%      irrespective of the number of available reporting years.
%
%   6. Partition global ER variance into within-reactor (interannual)
%      and between-reactor components.
%
%   7. Calculate total empirical variance as the sum of within-
%      reactor and between-reactor variance.
%
% Input:
%   data/processed/reactor_ER_patched.mat
%   data/processed/reactor_matching_final.mat
%
% Output:
%   data/processed/global_ER.mat
%
%   globalER : Global reactor-type-specific ER and variance statistics.
%   donors   : Reporting entities used in global ER calibration,
%              including the number of individual reactors represented.
%
% Units:
%   ER and standard deviation : Dimensionless.
%   ER variance               : Dimensionless squared.
%
% Assumptions:
%   Organic 14C emissions are used as a proxy for 14CH4 emissions.
%
%   The Slovenian organic/inorganic reversal implemented in
%   patch_slovenia_ER.m is retained as a methodological assumption.
%
%   Only annual emission ratios are used for calibration.
%
%   Each individual reactor receives equal weight. Reactors with
%   longer reporting histories do not receive additional weight.
%
%   Grouped reporting entities are weighted by the number of
%   individual reactors represented in the reactor crosswalk.
%
%   No additional emission weighting, electricity weighting,
%   temporal weighting, or country weighting is applied.
%
%   Explicitly reported zero emission ratios are retained.
%
%   Population-normalized empirical variances are used to obtain
%   an exact within- and between-entity variance decomposition.
%
% Limitations:
%   Grouped reporting entities provide a common emission ratio for
%   several reactors. Their individual ratios and within-group
%   variability cannot be independently resolved.
%
%   Reactor-number weighting therefore approximates equal weighting
%   across individual reactors.
%
%   For reporting entities with only one annual observation,
%   empirical within-entity variance is zero by definition.
%   This does not imply zero physical or predictive uncertainty.
%
%   Differences between countries may reflect reactor operation,
%   emission treatment, decommissioning, or reporting methodology.
%
%   The calculated standard deviations represent empirical
%   variability rather than uncertainty in the global mean.
%
%   No additional flagged observations are removed or corrected.
%   No missing organic emissions are estimated in this script.
%
% Dependencies:
%   import_emissions.m
%   patch_slovenia_ER.m
%   audit_reactor_ER_patched.m
%   match_reactors_manual.m

clc
clear
close all

%% Load processed data

project = currentProject;
rootDir = project.RootFolder;

processedDir = fullfile(rootDir, 'data', 'processed');

load(fullfile(processedDir, 'reactor_ER_patched.mat'));

load(fullfile(processedDir, 'reactor_matching_final.mat'));

%% Define global ER calibration parameters

targetTypes = ["PWR"; "VVER"; "BWR"];

excludeUSA = true;

%% Identify eligible reporting entities

idx = ismember(reactorER.ReactorType, targetTypes) ...
    & isfinite(reactorER.ER_mean) ...
    & reactorER.N_validER > 0;

if excludeUSA

    idx = idx & reactorER.Country ~= "USA";

end

donors = reactorER(idx,:);

%% Determine number of individual reactors per reporting entity

donors.N_reactors = zeros(height(donors),1);

for i = 1:height(donors)

    idx = reactorMap.ReportingID == donors.ReportingID(i);

    ids = unique(reactorMap.ReactorID(idx));

    donors.N_reactors(i) = numel(ids);

end

assert(all(donors.N_reactors > 0), ...
    'One or more donor entities lack reactor mappings.');

%% Check for overlapping donor reporting entities

% Each individual reactor should be represented only once in
% the global ER calibration population.

donorMap = reactorMap( ...
    ismember(reactorMap.ReportingID, donors.ReportingID), :);

assert(numel(unique(donorMap.ReactorID)) == height(donorMap), ...
    'Overlapping donor reporting entities detected.');

%% Convert sample variance to population variance

% The reactor-specific audit calculated sample variance:
%
%   s^2 = sum((ER - meanER).^2) / (N - 1)
%
% Convert to population-normalized empirical variance:
%
%   var_pop = s^2 * (N - 1) / N

donors.ER_population_var = zeros(height(donors),1);

idx = donors.N_validER >= 2;

donors.ER_population_var(idx) = ...
    donors.ER_var(idx) ...
    .* (donors.N_validER(idx) - 1) ...
    ./ donors.N_validER(idx);

%% Initialize global ER table

globalER = table(targetTypes, ...
    'VariableNames', {'ReactorType'});

n = height(globalER);

globalER.N_countries = zeros(n,1);
globalER.N_entities = zeros(n,1);
globalER.N_reactors = zeros(n,1);
globalER.N_validER = zeros(n,1);

globalER.ER_mean = nan(n,1);

globalER.ER_within_var = nan(n,1);
globalER.ER_between_var = nan(n,1);
globalER.ER_total_var = nan(n,1);

globalER.ER_within_std = nan(n,1);
globalER.ER_between_std = nan(n,1);
globalER.ER_total_std = nan(n,1);

%% Calculate global ER statistics

for i = 1:n

    %% Select reactor type

    S = donors(donors.ReactorType == targetTypes(i), :);

    if isempty(S)

        warning('No valid ER donors for %s.', targetTypes(i));
        continue

    end

    %% Define reactor-number weights

    w = S.N_reactors;

    W = sum(w);

    %% Bookkeeping

    globalER.N_countries(i) = numel(unique(S.Country));

    globalER.N_entities(i) = height(S);

    globalER.N_reactors(i) = W;

    globalER.N_validER(i) = sum(S.N_validER);

    %% Calculate global mean ER

    ER_mean = sum(w .* S.ER_mean) / W;

    %% Calculate within-reactor variance

    withinVar = sum(w .* S.ER_population_var) / W;

    %% Calculate between-reactor variance

    betweenVar = sum(w .* ...
        (S.ER_mean - ER_mean).^2) / W;

    %% Calculate total empirical variance

    totalVar = withinVar + betweenVar;

    %% Store global mean and variance components

    globalER.ER_mean(i) = ER_mean;

    globalER.ER_within_var(i) = withinVar;
    globalER.ER_between_var(i) = betweenVar;
    globalER.ER_total_var(i) = totalVar;

    %% Store standard deviations

    globalER.ER_within_std(i) = sqrt(withinVar);
    globalER.ER_between_std(i) = sqrt(betweenVar);
    globalER.ER_total_std(i) = sqrt(totalVar);

end

%% Validate global ER

valid = isfinite(globalER.ER_mean);

assert(all(globalER.ER_mean(valid) >= 0 ...
    & globalER.ER_mean(valid) <= 1), ...
    'Global ER outside physical bounds.');

%% Display global ER statistics

fprintf('\nGlobal ER calibration:\n\n');

fprintf('USA excluded              : %d\n', excludeUSA);
fprintf('Donor reporting entities  : %d\n', height(donors));
fprintf('Individual reactors       : %d\n', sum(donors.N_reactors));
fprintf('Valid annual observations : %d\n', sum(donors.N_validER));

disp(globalER(:, {'ReactorType', ...
    'N_countries','N_entities','N_reactors','N_validER', ...
    'ER_mean','ER_within_std','ER_between_std','ER_total_std'}));

%% Display donor population

donors = sortrows(donors, ...
    {'ReactorType','Country','Reactor'});

disp(donors(:, {'Country','Reactor','ReactorType', ...
    'N_reactors','N_validER','ER_mean','ER_std'}));

%% Summarize donor country contributions

% Quantify the contribution of each country to the global ER
% calibration separately for each reactor type.
%
% Statistical weights are based on the number of individual
% reactors represented, rather than the number of reporting years.

[G, countryContribution] = findgroups(donors(:, ...
    {'ReactorType','Country'}));

countryContribution.N_entities = ...
    splitapply(@numel, donors.N_reactors, G);

countryContribution.N_reactors = ...
    splitapply(@sum, donors.N_reactors, G);

countryContribution.N_validER = ...
    splitapply(@sum, donors.N_validER, G);

%% Calculate reactor-weighted country ER

countryContribution.ER_mean = splitapply( ...
    @(ER,w) sum(ER .* w) / sum(w), ...
    donors.ER_mean, donors.N_reactors, G);

%% Calculate relative contribution to global ER calibration

countryContribution.Weight_pct = ...
    nan(height(countryContribution),1);

for i = 1:numel(targetTypes)

    idx = countryContribution.ReactorType == targetTypes(i);

    totalReactors = sum(countryContribution.N_reactors(idx));

    countryContribution.Weight_pct(idx) = ...
        countryContribution.N_reactors(idx) ...
        ./ totalReactors .* 100;

end

%% Sort and display donor country contributions

countryContribution = sortrows(countryContribution, ...
    {'ReactorType','Weight_pct'}, ...
    {'ascend','descend'});

fprintf('\nDonor country contributions:\n\n');

disp(countryContribution);

%% Save global ER statistics

save(fullfile(processedDir, 'global_ER.mat'), ...
    'globalER', 'donors', 'excludeUSA');

fprintf('\nGlobal ER statistics saved.\n');