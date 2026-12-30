%% Description
% Identify and match unique nuclear reactor identifiers between the
% gaseous 14C emissions inventory and the nuclear electricity
% production inventory compiled by Laemmel and colleagues.
%
% The electricity production inventory serves as the reference for
% individual reactor identifiers because it provides reactor-level
% electricity generation, geographic coordinates, and operational dates.
%
% Methodology:
%   1. Select PWR, BWR, VVER, and HWGCR reactors.
%   2. Extract unique reporting identifiers from the gaseous emissions
%      inventory for the study period beginning in 2010.
%   3. Extract unique individual reactor identifiers from the entire
%      electricity production inventory, including historical reactors.
%   4. Assign reference reactor IDs using country and reactor name.
%   5. Match gaseous emission reporting identifiers to the electricity
%      inventory using exact country, reactor name, and reactor type.
%   6. Attempt a second matching pass after normalizing capitalization,
%      spaces, hyphens, and underscores in reactor names.
%   7. Retain unmatched or ambiguous identifiers for subsequent review.
%
% Input:
%   data/processed/gaseous_emissions.mat
%   data/processed/electricity_production_patched.mat
%
% Output:
%   data/processed/reactor_matching.mat
%
%   reactorList  : Unique reference reactors from electricity data.
%   emissionList : Unique gaseous emission reporting identifiers.
%   matchTable   : Preliminary mapping between the two inventories.
%   unmatched    : Reporting identifiers requiring further review.
%
% Assumptions:
%   Country and reactor type must agree between inventories.
%   Reactor names from the electricity inventory are used as the
%   reference naming convention.
%   Historical reactors are retained because gaseous emissions may
%   continue after permanent shutdown.
%
% Limitations:
%   This script performs preliminary one-to-one matching only.
%   Grouped reporting identifiers, such as Forsmark 1-3, are not
%   automatically assigned to individual reactors.
%   No fuzzy matching, emission aggregation, deduplication of
%   emission records, or emission estimation is performed.
%
% Dependencies:
%   import_emissions.m
%   import_electricity.m
%   patch_electricity.m

clc
clear
close all

%% Load processed inventories

project = currentProject;

processedDir = fullfile(project.RootFolder, ...
    'data', 'processed');

load(fullfile(processedDir, 'gaseous_emissions.mat'));

load(fullfile(processedDir, ...
    'electricity_production_patched.mat'));

%% Define study parameters

startYear = 2010;

targetTypes = ["PWR", "BWR", "VVER", "HWGCR"];

%% Extract unique electricity reactor identifiers

% Retain all available years for reactor identification.

P = electricity( ...
    ismember(electricity.ReactorType, targetTypes), :);

reactorList = unique(P(:, ...
    {'Country','Site','ReactorType'}));

reactorList = sortrows(reactorList, ...
    {'Country','Site'});

%% Assign unique reference reactor IDs

reactorList.ReactorID = ...
    reactorList.Country + "::" + reactorList.Site;

assert(numel(unique(reactorList.ReactorID)) ...
    == height(reactorList), ...
    'Duplicate reference reactor IDs detected.');

%% Extract unique gaseous emission reporting identifiers

E = emissions(emissions.Year >= startYear ...
    & ismember(emissions.ReactorType, targetTypes), :);

emissionList = unique(E(:, ...
    {'Country','Reactor','ReactorType'}));

emissionList = sortrows(emissionList, ...
    {'Country','Reactor'});

%% Assign gaseous emission reporting IDs

emissionList.ReportingID = ...
    emissionList.Country + "::" + emissionList.Reactor;

assert(numel(unique(emissionList.ReportingID)) ...
    == height(emissionList), ...
    'Duplicate reporting IDs detected.');

%% Normalize reactor names for secondary matching

normalizeName = @(x) regexprep( ...
    lower(strtrim(x)), '[\s_-]+', '');

reactorList.NormalizedName = ...
    normalizeName(reactorList.Site);

emissionList.NormalizedName = ...
    normalizeName(emissionList.Reactor);

%% Initialize matching table

matchTable = emissionList;

n = height(matchTable);

matchTable.MatchedSite = strings(n,1);
matchTable.ReactorID   = strings(n,1);
matchTable.MatchMethod = repmat("unmatched", n,1);

%% Pass 1: Exact matching

for i = 1:n

    idx = reactorList.Country == matchTable.Country(i) ...
        & reactorList.ReactorType == matchTable.ReactorType(i) ...
        & reactorList.Site == matchTable.Reactor(i);

    if sum(idx) == 1

        matchTable.MatchedSite(i) = reactorList.Site(idx);
        matchTable.ReactorID(i) = reactorList.ReactorID(idx);
        matchTable.MatchMethod(i) = "exact";

    elseif sum(idx) > 1

        matchTable.MatchMethod(i) = "ambiguous";

    end

end

%% Pass 2: Normalized name matching

for i = 1:n

    if matchTable.MatchMethod(i) ~= "unmatched"
        continue
    end

    % Exclude apparent reactor groups from normalized matching.
    % Examples: Forsmark 1-3 and Gundremmingen B-C.

    name = char(matchTable.Reactor(i));

    groupPattern = '\d\s*-\s*\d$|\s[A-Za-z]\s*-\s*[A-Za-z]$';

    if ~isempty(regexp(name, groupPattern, 'once'))
        continue
    end

    idx = reactorList.Country == matchTable.Country(i) ...
        & reactorList.ReactorType == matchTable.ReactorType(i) ...
        & reactorList.NormalizedName ...
            == matchTable.NormalizedName(i);

    if sum(idx) == 1

        matchTable.MatchedSite(i) = reactorList.Site(idx);
        matchTable.ReactorID(i) = reactorList.ReactorID(idx);
        matchTable.MatchMethod(i) = "normalized";

    elseif sum(idx) > 1

        matchTable.MatchMethod(i) = "ambiguous";

    end

end

%% Extract unmatched and ambiguous identifiers

unmatched = matchTable( ...
    ~ismember(matchTable.MatchMethod, ...
    ["exact", "normalized"]), :);

%% Matching summary

fprintf('\nReactor matching summary:\n\n');

fprintf('Unique electricity reactors : %d\n', ...
    height(reactorList));

fprintf('Unique emission identifiers : %d\n', ...
    height(emissionList));

fprintf('Exact matches               : %d\n', ...
    sum(matchTable.MatchMethod == "exact"));

fprintf('Normalized matches          : %d\n', ...
    sum(matchTable.MatchMethod == "normalized"));

fprintf('Ambiguous matches           : %d\n', ...
    sum(matchTable.MatchMethod == "ambiguous"));

fprintf('Unmatched identifiers       : %d\n', ...
    sum(matchTable.MatchMethod == "unmatched"));

%% Display normalized matches for inspection

disp(matchTable(matchTable.MatchMethod == "normalized", ...
    {'Country','Reactor','MatchedSite','ReactorType'}));

%% Display remaining unmatched identifiers

disp(unmatched(:, {'Country','Reactor','ReactorType'}));

%% Save preliminary matching results

save(fullfile(processedDir, 'reactor_matching.mat'), ...
    'reactorList', 'emissionList', 'matchTable', 'unmatched');