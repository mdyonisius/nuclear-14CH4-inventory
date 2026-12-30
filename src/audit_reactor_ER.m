%% Description
% Calculate reactor-specific organic radiocarbon emission ratios (ER)
% and their interannual variability using the gaseous 14C emissions
% inventory compiled by Laemmel et al.
%
% The purpose of this analysis is to establish historical reactor-specific
% ER values that can subsequently be used to estimate organic 14C emissions
% in years when the same reactor reports only total gaseous emissions.
%
% The emission ratio is defined as:
%
%   ER = C14_org / (C14_org + C14_inorg)
%
% Methodology:
%   1. Select annual gaseous emission records from 2010 onward for
%      PWR, BWR, VVER, and HWGCR reactors.
%
%   2. Retain the original reporting identifiers. Individual reactors
%      and grouped reactors are treated as separate reporting entities.
%
%   3. Calculate annual ER where both organic and inorganic emissions
%      are quantified, non-negative, and their sum is greater than zero.
%
%   4. Calculate the arithmetic mean, sample variance, standard
%      deviation, minimum, and maximum of annual ER values for
%      each reporting entity.
%
%   5. Identify years with reported total emissions but without
%      quantified organic and inorganic emissions.
%
%   6. Identify reporting entities that can use their own historical
%      ER to estimate organic emissions in total-only reporting years.
%
% Input:
%   data/processed/gaseous_emissions.mat
%
% Output:
%   data/processed/reactor_ER.mat
%
%   annualER  : Annual emission ratios and data availability.
%   reactorER : Reactor-specific ER statistics and interannual variance.
%
% Units:
%   Organic and inorganic emissions : GBq per calendar year.
%   ER, mean ER, and standard deviation : Dimensionless.
%   ER variance : Dimensionless squared.
%
% Assumptions:
%   Organic 14C emissions are used as a proxy for 14CH4 emissions.
%
%   Only original annual reporting records are used for ER estimation.
%   Weekly, monthly, and quarterly records are excluded to avoid
%   double counting overlapping reporting periods and to maintain
%   consistent temporal weighting.
%
%   Each valid annual ER receives equal statistical weight.
%
%   Missing emissions are not interpreted as zero. Explicitly reported
%   zero organic emissions are retained, provided that the sum of
%   organic and inorganic emissions is greater than zero.
%
% Limitations:
%   Grouped reporting entities are not separated into individual
%   reactors because reactor-specific speciation is unavailable.
%
%   Sample variance cannot be calculated from a single annual
%   observation and is therefore assigned NaN.
%
%   Reported ER variability does not necessarily represent physical
%   emission variability. Some inventories, particularly the USA,
%   may use prescribed rather than independently measured speciation.
%
%   Subannual emission records are excluded only from ER estimation.
%   They will still be considered when constructing the final daily
%   emission inventory.
%
%   This script does not estimate missing emissions, calculate
%   country-specific or global ER, or calculate electricity-based
%   emission factors (EF).
%
% Dependencies:
%   import_emissions.m

clc
clear
close all

%% Load processed gaseous emissions data

project = currentProject;
rootDir = project.RootFolder;

processedDir = fullfile(rootDir, 'data', 'processed');

load(fullfile(processedDir, 'gaseous_emissions.mat'));

%% Define study parameters

startYear = 2010;

targetTypes = ["PWR", "BWR", "VVER", "HWGCR"];

%% Select annual gaseous emission records

T = emissions(emissions.Year >= startYear ...
    & ismember(emissions.ReactorType, targetTypes) ...
    & emissions.Resolution == "annual", :);

T.ReportingID = T.Country + "::" + T.Reactor;

%% Check for duplicate annual records

keys = T(:, {'ReportingID','Year'});

assert(height(unique(keys)) == height(keys), ...
    'Duplicate annual emission records detected.');

%% Initialize annual emission ratio table

annualER = T(:, {'Country','Reactor','ReactorType', ...
    'ReportingID','Year'});

n = height(annualER);

annualER.Org_GBq = T.C14_org_GBq;
annualER.Inorg_GBq = T.C14_inorg_GBq;
annualER.Total_GBq = T.C14_tot_GBq;

annualER.ER = nan(n,1);

annualER.ResolutionUsed = strings(n,1);
annualER.SourceFile = T.SourceFile;

%% Identify records with valid speciated emissions

totalSpeciated = annualER.Org_GBq + annualER.Inorg_GBq;

valid = isfinite(annualER.Org_GBq) ...
    & isfinite(annualER.Inorg_GBq) ...
    & annualER.Org_GBq >= 0 ...
    & annualER.Inorg_GBq >= 0 ...
    & totalSpeciated > 0;

%% Calculate annual emission ratios

annualER.ER(valid) = annualER.Org_GBq(valid) ...
    ./ totalSpeciated(valid);

annualER.ResolutionUsed(valid) = "annual";

%% Identify total-only emission records

% Total emissions are quantified and positive, but neither organic
% nor inorganic emissions is quantified.

annualER.HasTotalOnly = ...
    isfinite(annualER.Total_GBq) ...
    & annualER.Total_GBq > 0 ...
    & isnan(annualER.Org_GBq) ...
    & isnan(annualER.Inorg_GBq);

%% Identify years requiring ER-based estimation

annualER.NeedsER = annualER.HasTotalOnly ...
    & isnan(annualER.ER);

%% Identify unique reactor reporting entities

[G, reactorER] = findgroups(annualER(:, ...
    {'Country','Reactor','ReactorType','ReportingID'}));

n = height(reactorER);

%% Initialize reactor-specific statistics

reactorER.N_years = zeros(n,1);
reactorER.N_validER = zeros(n,1);
reactorER.N_needsER = zeros(n,1);

reactorER.ER_mean = nan(n,1);
reactorER.ER_var = nan(n,1);
reactorER.ER_std = nan(n,1);

reactorER.ER_min = nan(n,1);
reactorER.ER_max = nan(n,1);

%% Calculate reactor-specific ER statistics

for i = 1:n

    S = annualER(G == i, :);

    % Retain valid annual emission ratios.

    ER = S.ER(isfinite(S.ER));

    % Bookkeeping of annual data availability.

    reactorER.N_years(i) = height(S);

    reactorER.N_validER(i) = numel(ER);

    reactorER.N_needsER(i) = sum(S.NeedsER);

    % Skip entities without valid emission ratios.

    if isempty(ER)
        continue
    end

    %% Calculate mean and range

    reactorER.ER_mean(i) = mean(ER);

    reactorER.ER_min(i) = min(ER);
    reactorER.ER_max(i) = max(ER);

    %% Calculate interannual sample variance

    % At least two annual observations are required to calculate
    % sample variance and standard deviation.

    if numel(ER) >= 2

        reactorER.ER_var(i) = var(ER, 0);

        reactorER.ER_std(i) = std(ER, 0);

    end

end

%% Identify reactors with historical ER information

reactorER.HasLocalER = reactorER.N_validER > 0;

reactorER.HasVariance = reactorER.N_validER >= 2;

%% Identify reactors that can use their own historical ER

reactorER.CanUseOwnER = reactorER.HasLocalER ...
    & reactorER.N_needsER > 0;

%% Sort output tables

annualER = sortrows(annualER, ...
    {'Country','Reactor','Year'});

reactorER = sortrows(reactorER, ...
    {'Country','Reactor'});

%% Validate calculated emission ratios

validER = annualER.ER(isfinite(annualER.ER));

assert(all(validER >= 0 & validER <= 1), ...
    'Emission ratio outside physical bounds.');

%% Summary of ER availability

fprintf('\nReactor-specific ER summary (annual records only):\n\n');

fprintf('Total reporting entities          : %d\n', ...
    height(reactorER));

fprintf('Total entity-year combinations    : %d\n', ...
    height(annualER));

fprintf('Valid annual ER values            : %d\n', ...
    sum(isfinite(annualER.ER)));

fprintf('Entities with calculable ER       : %d\n', ...
    sum(reactorER.HasLocalER));

fprintf('Entities with interannual variance: %d\n', ...
    sum(reactorER.HasVariance));

fprintf('Entities without ER               : %d\n', ...
    sum(~reactorER.HasLocalER));

%% Summary of historical ER applications

fprintf('\nHistorical ER availability:\n\n');

fprintf('Years requiring ER                : %d\n', ...
    sum(annualER.NeedsER));

fprintf('Entities requiring ER             : %d\n', ...
    sum(reactorER.N_needsER > 0));

fprintf('Entities that can use own ER      : %d\n', ...
    sum(reactorER.CanUseOwnER));

fprintf('Years that could use own ER       : %d\n', ...
    sum(reactorER.N_needsER(reactorER.CanUseOwnER)));

fprintf('Entities requiring external ER    : %d\n', ...
    sum(~reactorER.HasLocalER & reactorER.N_needsER > 0));

fprintf('Years requiring external ER       : %d\n', ...
    sum(reactorER.N_needsER(~reactorER.HasLocalER)));

%% Display reactor-specific ER statistics

disp(reactorER(reactorER.HasLocalER, ...
    {'Country','Reactor','ReactorType', ...
    'N_validER','ER_mean','ER_var','ER_std', ...
    'N_needsER'}));

%% Save reactor-specific ER statistics

save(fullfile(processedDir, 'reactor_ER.mat'), ...
    'annualER', 'reactorER');

%% Identify reporting entities requiring external ER

externalER = reactorER(~reactorER.HasLocalER ...
    & reactorER.N_needsER > 0, :);

%% Identify availability of country-specific ER

externalER.N_countryDonors = zeros(height(externalER),1);
externalER.ER_method = strings(height(externalER),1);

for i = 1:height(externalER)

    idx = reactorER.Country == externalER.Country(i) ...
        & reactorER.ReactorType == externalER.ReactorType(i) ...
        & reactorER.HasLocalER;

    externalER.N_countryDonors(i) = sum(idx);

    if any(idx)
        externalER.ER_method(i) = "country";
    else
        externalER.ER_method(i) = "global";
    end

end

%% Separate country-specific and global ER requirements

countryER_needed = externalER(externalER.ER_method == "country", :);

globalER_needed = externalER(externalER.ER_method == "global", :);

%% Summary

fprintf('\nExternal ER requirements:\n\n');

fprintf('Entities requiring country ER : %d\n', ...
    height(countryER_needed));

fprintf('Entities requiring global ER  : %d\n', ...
    height(globalER_needed));

fprintf('Years requiring country ER    : %d\n', ...
    sum(countryER_needed.N_needsER));

fprintf('Years requiring global ER     : %d\n', ...
    sum(globalER_needed.N_needsER));

%% Display entities requiring country-specific ER

disp(countryER_needed(:, {'Country','Reactor','ReactorType', ...
    'N_needsER','N_countryDonors'}));

%% Display entities requiring global ER

disp(globalER_needed(:, {'Country','Reactor','ReactorType', ...
    'N_needsER'}));

%% Summarize requirements by country and reactor type

ERcoverage = groupsummary(externalER, ...
    {'Country','ReactorType','ER_method'}, ...
    'sum','N_needsER');

disp(ERcoverage);