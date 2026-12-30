%% Description
% Calculate annual electricity-based organic 14C emission factors
% and characterize their historical variability from 2010 to 2023.
%
% Compare two donor populations:
%   1. Full inventory, including ER-estimated organic emissions.
%   2. Reported organic emissions, including corrected Slovenia data.
%
% For each reporting entity, calculate arithmetic mean, electricity-
% weighted mean, median, standard deviation, and range of annual EF.
%
% Identify unusually low electricity production years and large EF
% values for subsequent review.
%
% Input:
%   data/processed/emission_electricity_pairs_patched.mat
%
% Output:
%   data/processed/reactor_EF.mat
%
%   annualEF          : Individual annual EF values.
%   reactorEF         : Historical EF statistics, full inventory.
%   reactorEF_reported: Historical EF statistics, reported only.
%   typeSummary       : EF distributions by reactor type and scenario.
%   lowPowerRecords   : Low electricity production diagnostics.
%
% Units:
%   Organic emissions : GBq
%   Electricity       : GWh
%   EF                : GBq/GWh
%   EF variance       : (GBq/GWh)^2
%
% Assumptions and limitations:
%   Organic 14C emissions are used as a proxy for 14CH4 emissions.
%   Grouped reporting entities remain grouped.
%   Zero organic emissions are retained.
%   Records with zero or unresolved electricity are excluded.
%   ER-estimated emissions are retained but identified separately.
%   Low electricity production is flagged, not excluded.
%   Grouped emissions may include contributions from retired units.
%
% No country or global EF is finalized, and no emissions are patched.
% Forward extrapolation to 2024-2025 is excluded.
%
% Dependencies:
%   patch_emission_electricity_pairs.m

clc
clear
close all

%% Load processed data

project = currentProject;

processedDir = fullfile(project.RootFolder, ...
    'data', 'processed');

load(fullfile(processedDir, ...
    'emission_electricity_pairs_patched.mat'), ...
    'annualPairs');

%% Define parameters

startYear = 2010;
endYear = 2023;

targetTypes = ["PWR","BWR","VVER"];

% Flag years with electricity production below 10% of the
% maximum observed production for that reporting entity.
% This is a diagnostic threshold, not an exclusion criterion.

lowPowerThreshold = 0.10;

%% Select eligible EF donors

annualEF = annualPairs( ...
    annualPairs.PotentialEFDonor ...
    & annualPairs.Year >= startYear ...
    & annualPairs.Year <= endYear ...
    & ismember(annualPairs.ReactorType, targetTypes),:);

assert(all(isfinite(annualEF.Electricity_GWh) ...
    & annualEF.Electricity_GWh > 0), ...
    'Invalid electricity production detected.');

assert(all(isfinite(annualEF.Annual_org_GBq) ...
    & annualEF.Annual_org_GBq >= 0), ...
    'Invalid organic emissions detected.');

%% Calculate annual emission factors

annualEF.EF = annualEF.Annual_org_GBq ...
    ./ annualEF.Electricity_GWh;

%% Identify reported-organic donor population

annualEF.IsReportedDonor = ismember( ...
    annualEF.Provenance, ...
    ["reported","Slovenia_corrected"]);

annualEF.IsERestimated = ...
    annualEF.Provenance == "ER_estimated";

%% Identify years of unusually low electricity production

[G, ~] = findgroups(annualEF(:, ...
    {'ReportingID','ReactorType'}));

maxPower = splitapply(@max, ...
    annualEF.Electricity_GWh, G);

annualEF.MaxHistoricalPower_GWh = maxPower(G);

annualEF.RelativePower = ...
    annualEF.Electricity_GWh ...
    ./ annualEF.MaxHistoricalPower_GWh;

annualEF.LowPower = ...
    annualEF.RelativePower < lowPowerThreshold;

%% Calculate historical EF statistics

% Scenario A: Full donor inventory

reactorEF = summarizeEF(annualEF);

% Scenario B: Reported organic emissions only

reactorEF_reported = summarizeEF( ...
    annualEF(annualEF.IsReportedDonor,:));

%% Compare EF distributions by reactor type

scenarios = ["full_inventory","reported_only"];

typeSummary = table();

for i = 1:numel(scenarios)

    if scenarios(i) == "full_inventory"

        D = annualEF;

    else

        D = annualEF(annualEF.IsReportedDonor,:);

    end

    [G, S] = findgroups(D(:,{'ReactorType'}));

    S.Scenario = repmat(scenarios(i), height(S), 1);

    S.N_entity_years = splitapply( ...
        @numel, D.EF, G);

    S.N_entities = splitapply( ...
        @(x) numel(unique(x)), D.ReportingID, G);

    S.N_countries = splitapply( ...
        @(x) numel(unique(x)), D.Country, G);

    S.N_zero_EF = splitapply( ...
        @sum, D.EF == 0, G);

    S.N_low_power = splitapply( ...
        @sum, D.LowPower, G);

    S.EF_mean = splitapply(@mean, D.EF, G);

    S.EF_median = splitapply(@median, D.EF, G);

    S.EF_std = splitapply(@sampleSD, D.EF, G);

    S.EF_min = splitapply(@min, D.EF, G);

    S.EF_max = splitapply(@max, D.EF, G);

    S.EF_p05 = splitapply( ...
        @(x) prctile(x,5), D.EF, G);

    S.EF_p95 = splitapply( ...
        @(x) prctile(x,95), D.EF, G);

    S.EF_weighted = splitapply( ...
        @sum, D.Annual_org_GBq, G) ...
        ./ splitapply(@sum, D.Electricity_GWh, G);

    typeSummary = [typeSummary; S];

end

%% Identify low electricity production records

lowPowerRecords = annualEF(annualEF.LowPower,:);

lowPowerRecords = sortrows(lowPowerRecords, ...
    'RelativePower', 'ascend');

%% Display overall EF audit

fprintf('\nAnnual EF audit: %d-%d\n\n', ...
    startYear, endYear);

fprintf('Total eligible entity-years : %d\n', ...
    height(annualEF));

fprintf('Reported organic donors     : %d\n', ...
    sum(annualEF.IsReportedDonor));

fprintf('ER-estimated organic donors : %d\n', ...
    sum(annualEF.IsERestimated));

fprintf('Reporting entities          : %d\n', ...
    height(reactorEF));

fprintf('Zero EF records             : %d\n', ...
    sum(annualEF.EF == 0));

fprintf('Low electricity records     : %d\n', ...
    sum(annualEF.LowPower));

%% Display EF distributions by reactor type

fprintf('\nEF distributions by reactor type:\n\n');

disp(typeSummary);

%% Display reporting entity summary

fprintf('\nReporting entity EF statistics:\n\n');

disp(reactorEF(:, {
    'Country','Reactor','ReactorType', ...
    'N_years','N_reported','N_ER_estimated', ...
    'EF_mean','EF_weighted','EF_std', ...
    'EF_min','EF_max'}));

%% Display low electricity production records

fprintf('\nLow electricity production records:\n\n');

disp(lowPowerRecords(:, {
    'Country','Reactor','ReactorType','Year', ...
    'Provenance','Annual_org_GBq','Electricity_GWh', ...
    'RelativePower','EF'}));

%% Display largest annual EF values for each reactor type

for i = 1:numel(targetTypes)

    D = annualEF( ...
        annualEF.ReactorType == targetTypes(i),:);

    D = sortrows(D, 'EF', 'descend');

    fprintf('\nLargest annual EF values: %s\n\n', ...
        targetTypes(i));

    disp(D(1:min(10,height(D)), {
        'Country','Reactor','Year','Provenance', ...
        'Annual_org_GBq','Electricity_GWh', ...
        'RelativePower','EF','LowPower'}));

end

%% Save EF audit

save(fullfile(processedDir, 'reactor_EF.mat'), ...
    'annualEF', ...
    'reactorEF', ...
    'reactorEF_reported', ...
    'typeSummary', ...
    'lowPowerRecords', ...
    'lowPowerThreshold');

fprintf('\nReactor EF audit saved.\n');

%% Local function: Summarize historical EF

function S = summarizeEF(T)

    [G, S] = findgroups(T(:, {
        'Country','Reactor','ReactorType','ReportingID'}));

    S.N_years = splitapply(@numel, T.EF, G);

    S.FirstYear = splitapply(@min, T.Year, G);

    S.LastYear = splitapply(@max, T.Year, G);

    S.N_reported = splitapply( ...
        @sum, T.IsReportedDonor, G);

    S.N_ER_estimated = splitapply( ...
        @sum, T.IsERestimated, G);

    S.N_zero_EF = splitapply( ...
        @sum, T.EF == 0, G);

    S.N_low_power = splitapply( ...
        @sum, T.LowPower, G);

    %% Cumulative emissions and electricity

    S.Total_org_GBq = splitapply( ...
        @sum, T.Annual_org_GBq, G);

    S.Total_electricity_GWh = splitapply( ...
        @sum, T.Electricity_GWh, G);

    %% Historical EF statistics

    S.EF_mean = splitapply(@mean, T.EF, G);

    S.EF_weighted = S.Total_org_GBq ...
        ./ S.Total_electricity_GWh;

    S.EF_median = splitapply(@median, T.EF, G);

    S.EF_std = splitapply(@sampleSD, T.EF, G);

    S.EF_var = S.EF_std.^2;

    S.EF_min = splitapply(@min, T.EF, G);

    S.EF_max = splitapply(@max, T.EF, G);

    S.EF_mean_minus_weighted = ...
        S.EF_mean - S.EF_weighted;

end

%% Local function: Sample standard deviation

function s = sampleSD(x)

    if numel(x) < 2

        s = NaN;

    else

        s = std(x,0);

    end

end