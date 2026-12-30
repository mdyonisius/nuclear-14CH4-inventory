%% Description
% Identify missing organic 14C emissions requiring electricity-based
% emission factor (EF) estimation during 2010-2023.
%
% Classify missing reactor-years according to available EF constraints:
%
%   1. Historical individual reactor EF.
%   2. Historical grouped reactor EF.
%   3. Country-specific EF.
%   4. Global reactor-type-specific EF.
%
% Existing individual and grouped emission records take precedence
% over EF-based estimates.
%
% Input:
%   data/processed/reactor_EF.mat
%   data/processed/emission_electricity_pairs_patched.mat
%   data/processed/electricity_production_patched.mat
%   data/processed/reactor_matching_final.mat
%
% Output:
%   data/processed/EF_patch_requirements.mat
%
%   missingEF      : Individual reactor-years requiring EF.
%   methodSummary  : Overall patching requirements.
%   typeSummary    : Patching requirements by reactor type.
%   countrySummary : Patching requirements by country and type.
%   historicalSummary : Historical EF patching candidates.
%
% Units:
%   Electricity : GWh (individual records), TWh (summaries).
%   EF          : GBq/GWh.
%
% Assumptions and limitations:
%   Only reactor-years with positive electricity production
%   require EF-based emission estimation.
%
%   Both reported and ER-estimated historical emissions are
%   considered potential EF constraints.
%
%   Historical individual EF takes precedence over group EF.
%   Historical group EF assumes that the group is representative
%   of its individual member reactors.
%
%   Ambiguous historical donor mappings are flagged and assigned
%   to the next available EF category.
%
%   Donor availability does not establish statistical robustness.
%   No minimum number of historical observations is imposed.
%
%   The mixed PWR-PHWR Qinshan group remains excluded as an
%   organic emission constraint.
%
%   No emissions are estimated or modified.
%   Forward extrapolation to 2024-2025 is excluded.
%
% Dependencies:
%   audit_reactor_EF.m
%   patch_emission_electricity_pairs.m
%   patch_electricity.m
%   match_reactors_manual.m

clc
clear
close all

%% Load processed data

project = currentProject;

processedDir = fullfile(project.RootFolder, ...
    'data', 'processed');

load(fullfile(processedDir, ...
    'reactor_EF.mat'), 'reactorEF');

load(fullfile(processedDir, ...
    'emission_electricity_pairs_patched.mat'), ...
    'annualPairs');

load(fullfile(processedDir, ...
    'electricity_production_patched.mat'), ...
    'electricity');

load(fullfile(processedDir, ...
    'reactor_matching_final.mat'), ...
    'reactorMap');

%% Define audit parameters

startYear = 2010;
endYear = 2023;

targetTypes = ["PWR","BWR","VVER"];

%% Identify reactor-years with positive electricity production

electricity.ReactorID = electricity.Country ...
    + "::" + electricity.Site;

E = electricity( ...
    electricity.Year >= startYear ...
    & electricity.Year <= endYear ...
    & ismember(electricity.ReactorType, targetTypes) ...
    & isfinite(electricity.Electricity_supplied_GWh) ...
    & electricity.Electricity_supplied_GWh > 0,:);

electricityKey = E.ReactorID ...
    + "::" + string(E.Year);

assert(numel(unique(electricityKey)) == height(E), ...
    'Duplicate electricity reactor-years detected.');

%% Prepare reactor crosswalk

map = unique(reactorMap(:, ...
    {'ReportingID','ReactorID'}));

%% Identify existing emission coverage

% Include all existing emission constraints, regardless of
% their eligibility for EF calibration.

A = annualPairs( ...
    annualPairs.Year >= startYear ...
    & annualPairs.Year <= endYear ...
    & ismember(annualPairs.ReactorType, targetTypes),:);

covered = A(:, {'ReportingID','Year'});

covered = innerjoin(covered, map, ...
    'Keys', 'ReportingID');

coveredKey = unique(covered.ReactorID ...
    + "::" + string(covered.Year));

%% Identify reactor-years requiring EF estimation

missingEF = E(~ismember(electricityKey, coveredKey),:);

n = height(missingEF);

fprintf('\nHistorical emission gaps: %d-%d\n\n', ...
    startYear, endYear);

fprintf('Individual reactors requiring EF : %d\n', ...
    numel(unique(missingEF.ReactorID)));

fprintf('Reactor-years requiring EF       : %d\n', n);

fprintf('Electricity requiring EF         : %.3f TWh\n', ...
    sum(missingEF.Electricity_supplied_GWh)/1000);

%% Prepare historical EF donor population

D = reactorEF( ...
    ismember(reactorEF.ReactorType, targetTypes) ...
    & isfinite(reactorEF.EF_weighted) ...
    & reactorEF.EF_weighted >= 0 ...
    & reactorEF.N_years > 0,:);

% Explicit zero EF values remain valid donor candidates.

assert(numel(unique(D.ReportingID)) == height(D), ...
    'Duplicate historical EF reporting identifiers.');

assert(all(ismember(D.ReportingID, map.ReportingID)), ...
    'Historical EF donor lacks reactor mapping.');

%% Determine number of mapped reactors per donor

D.N_mapped_reactors = zeros(height(D),1);

for i = 1:height(D)

    idx = map.ReportingID == D.ReportingID(i);

    D.N_mapped_reactors(i) = ...
        numel(unique(map.ReactorID(idx)));

end

%% Expand historical donors through reactor crosswalk

% This is a donor-availability diagnostic.
% No emission activity is allocated to individual reactors.

donorMap = innerjoin(D, map, ...
    'Keys', 'ReportingID');

%% Initialize patch classification

missingEF.EF_method = strings(n,1);

missingEF.HistoricalDonorID = strings(n,1);

missingEF.HistoricalDonorName = strings(n,1);

missingEF.N_historical_individual = zeros(n,1);

missingEF.N_historical_group = zeros(n,1);

missingEF.N_historical_years = zeros(n,1);

missingEF.N_historical_reported = zeros(n,1);

missingEF.N_historical_ER_estimated = zeros(n,1);

missingEF.N_historical_group_members = zeros(n,1);

missingEF.N_country_donors = zeros(n,1);

missingEF.N_global_donors = zeros(n,1);

missingEF.AmbiguousHistoricalEF = false(n,1);

%% Classify EF patch requirements

for i = 1:n

    country = missingEF.Country(i);

    reactorType = missingEF.ReactorType(i);

    reactorID = missingEF.ReactorID(i);

    %% Identify historical donors for this reactor

    H = donorMap( ...
        donorMap.ReactorID == reactorID ...
        & donorMap.ReactorType == reactorType,:);

    H_individual = H(H.N_mapped_reactors == 1,:);

    H_group = H(H.N_mapped_reactors > 1,:);

    missingEF.N_historical_individual(i) = ...
        height(H_individual);

    missingEF.N_historical_group(i) = ...
        height(H_group);

    %% Identify country and global donors

    C = D(D.Country == country ...
        & D.ReactorType == reactorType,:);

    W = D(D.ReactorType == reactorType,:);

    missingEF.N_country_donors(i) = height(C);

    missingEF.N_global_donors(i) = height(W);

    %% Priority 1a: Historical individual reactor EF

    if height(H_individual) == 1

        donor = H_individual;

        missingEF.EF_method(i) = ...
            "historical_individual_EF";

    %% Priority 1b: Historical group EF

    elseif isempty(H_individual) ...
            && height(H_group) == 1

        donor = H_group;

        missingEF.EF_method(i) = ...
            "historical_group_EF";

    %% No unique historical donor

    else

        donor = H([],:);

        if height(H_individual) > 1 ...
                || height(H_group) > 1

            missingEF.AmbiguousHistoricalEF(i) = true;

        end

    end

    %% Record historical donor information

    if ~isempty(donor)

        missingEF.HistoricalDonorID(i) = ...
            donor.ReportingID;

        missingEF.HistoricalDonorName(i) = ...
            donor.Reactor;

        missingEF.N_historical_years(i) = ...
            donor.N_years;

        missingEF.N_historical_reported(i) = ...
            donor.N_reported;

        missingEF.N_historical_ER_estimated(i) = ...
            donor.N_ER_estimated;

        missingEF.N_historical_group_members(i) = ...
            donor.N_mapped_reactors;

        continue

    end

    %% Priority 2: Country-specific EF

    if ~isempty(C)

        missingEF.EF_method(i) = "country_EF";

    %% Priority 3: Global EF

    elseif ~isempty(W)

        missingEF.EF_method(i) = "global_EF";

    %% No available EF constraint

    else

        missingEF.EF_method(i) = "unresolved";

    end

end

%% Verify patch classifications

assert(all(strlength(missingEF.EF_method) > 0), ...
    'Unclassified reactor-years detected.');

%% Summarize overall patching requirements

methods = [
    "historical_individual_EF"
    "historical_group_EF"
    "country_EF"
    "global_EF"
    "unresolved"
    ];

methodSummary = table(methods, ...
    'VariableNames', {'EF_method'});

totalElectricity = sum( ...
    missingEF.Electricity_supplied_GWh);

for i = 1:numel(methods)

    idx = missingEF.EF_method == methods(i);

    methodSummary.N_reactors(i) = ...
        numel(unique(missingEF.ReactorID(idx)));

    methodSummary.N_reactor_years(i) = sum(idx);

    methodSummary.Reactor_years_pct(i) = ...
        100 * sum(idx) / n;

    methodSummary.Electricity_TWh(i) = ...
        sum(missingEF.Electricity_supplied_GWh(idx)) ...
        / 1000;

    methodSummary.Electricity_pct(i) = ...
        100 * sum(missingEF.Electricity_supplied_GWh(idx)) ...
        / totalElectricity;

end

%% Summarize patching requirements by reactor type

[G, typeSummary] = findgroups(missingEF(:, ...
    {'ReactorType','EF_method'}));

typeSummary.N_reactors = splitapply( ...
    @(x) numel(unique(x)), missingEF.ReactorID, G);

typeSummary.N_reactor_years = splitapply( ...
    @numel, missingEF.Year, G);

typeSummary.Electricity_TWh = splitapply( ...
    @sum, missingEF.Electricity_supplied_GWh, G) ...
    ./ 1000;

%% Summarize patching requirements by country

[G, countrySummary] = findgroups(missingEF(:, ...
    {'Country','ReactorType','EF_method'}));

countrySummary.N_reactors = splitapply( ...
    @(x) numel(unique(x)), missingEF.ReactorID, G);

countrySummary.N_reactor_years = splitapply( ...
    @numel, missingEF.Year, G);

countrySummary.N_country_donors = splitapply( ...
    @max, missingEF.N_country_donors, G);

countrySummary.Electricity_TWh = splitapply( ...
    @sum, missingEF.Electricity_supplied_GWh, G) ...
    ./ 1000;

%% Identify historical EF patching candidates

H = missingEF(ismember(missingEF.EF_method, [
    "historical_individual_EF"
    "historical_group_EF"
    ]),:);

%% Summarize historical patching candidates

if ~isempty(H)

    [G, historicalSummary] = findgroups(H(:, {
        'Country','Site','ReactorType','EF_method', ...
        'HistoricalDonorName','HistoricalDonorID'}));

    historicalSummary.N_missing_years = splitapply( ...
        @numel, H.Year, G);

    historicalSummary.MissingYears = splitapply( ...
        @(x) strjoin(string(sort(x)), ", "), ...
        H.Year, G);

    historicalSummary.N_donor_years = splitapply( ...
        @max, H.N_historical_years, G);

    historicalSummary.N_reported_donor_years = ...
        splitapply(@max, ...
        H.N_historical_reported, G);

    historicalSummary.N_ER_estimated_donor_years = ...
        splitapply(@max, ...
        H.N_historical_ER_estimated, G);

    historicalSummary.N_group_members = ...
        splitapply(@max, ...
        H.N_historical_group_members, G);

    historicalSummary.Electricity_TWh = splitapply( ...
        @sum, H.Electricity_supplied_GWh, G) ./ 1000;

else

    historicalSummary = table();

end

%% Compare with country-global-only methodology

countryAvailable = missingEF.N_country_donors > 0;

globalAvailable = missingEF.N_global_donors > 0;

fprintf('\nOriginal country-global hierarchy:\n\n');

fprintf('Country EF : %d reactor-years\n', ...
    sum(countryAvailable));

fprintf('Global EF  : %d reactor-years\n', ...
    sum(~countryAvailable & globalAvailable));

fprintf('Unresolved : %d reactor-years\n', ...
    sum(~countryAvailable & ~globalAvailable));

%% Display updated patching hierarchy

fprintf('\nUpdated EF patching hierarchy:\n\n');

disp(methodSummary);

fprintf('\nPatching requirements by reactor type:\n\n');

disp(typeSummary);

fprintf('\nPatching requirements by country:\n\n');

disp(countrySummary);

fprintf('\nHistorical EF patching candidates:\n\n');

disp(historicalSummary);

%% Identify weakly constrained historical EF candidates

singleYearDonors = H(H.N_historical_years == 1,:);

fprintf('\nHistorical patches with only one donor year:\n\n');

disp(singleYearDonors(:, {
    'Country','Site','ReactorType','Year', ...
    'HistoricalDonorName','EF_method'}));

%% Identify ambiguous historical EF candidates

ambiguousRecords = missingEF( ...
    missingEF.AmbiguousHistoricalEF,:);

fprintf('\nAmbiguous historical EF candidates: %d\n', ...
    height(ambiguousRecords));

disp(ambiguousRecords(:, {
    'Country','Site','ReactorType','Year', ...
    'N_historical_individual','N_historical_group', ...
    'EF_method'}));

%% Verify conservation of patch requirements

assert(sum(methodSummary.N_reactor_years) == n, ...
    'Inconsistent reactor-year counts.');

assert(abs(sum(methodSummary.Electricity_TWh) ...
    - totalElectricity/1000) < 1e-8, ...
    'Inconsistent electricity totals.');

%% Save audit results

save(fullfile(processedDir, ...
    'EF_patch_requirements.mat'), ...
    'missingEF', ...
    'methodSummary', ...
    'typeSummary', ...
    'countrySummary', ...
    'historicalSummary', ...
    'singleYearDonors', ...
    'ambiguousRecords', ...
    'startYear', 'endYear');

fprintf('\nEF patch requirements audit saved.\n');