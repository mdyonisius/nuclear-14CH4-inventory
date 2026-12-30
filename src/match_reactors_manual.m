%% Description
% Resolve the remaining naming inconsistencies between the gaseous
% 14C emissions inventory and the nuclear electricity production
% inventory following exact, normalized, and grouped reactor matching.
%
% Five gaseous emission reporting identifiers could not be matched
% automatically because their naming conventions differ from those
% used in the electricity production inventory.
%
% These identifiers have been manually reconciled by comparing
% reactor names, countries, and reactor classifications in the
% original Laemmel and colleagues' datasets.
%
% Methodology:
%   1. Load the previously established reactor crosswalk.
%   2. Explicitly define the remaining reporting ID to reactor ID
%      relationships.
%   3. Verify that each reporting ID and reference reactor ID exists
%      uniquely in the respective inventories.
%   4. Verify consistency of country and reactor classification.
%   5. Append the manually established relationships to the crosswalk.
%   6. Validate completeness and uniqueness of the final crosswalk.
%
% Input:
%   data/processed/reactor_matching_groups.mat
%
% Output:
%   data/processed/reactor_matching_final.mat
%
%   reactorList  : Unique reference electricity reactor identifiers.
%   emissionList : Unique gaseous emission reporting identifiers.
%   matchTable   : Matching status of each emission reporting entity.
%   reactorMap   : Complete reporting ID to reactor ID crosswalk.
%   unmatched    : Remaining unresolved reporting identifiers.
%
% Assumptions:
%   The electricity production inventory provides the reference
%   naming convention for individual reactors.
%
%   Grouped reporting identifiers can correspond to multiple
%   individual reactors of the same reactor type.
%
% Limitations:
%   This script establishes reactor identity only. It does not
%   distribute grouped emissions among individual reactors,
%   reconcile overlapping reporting intervals, or estimate emissions.
%
%   A reactor may occur under multiple reporting identifiers.
%   These relationships are intentionally retained and must be
%   accounted for during subsequent emission processing to avoid
%   double counting.
%
% Dependencies:
%   match_reactors.m
%   match_reactor_groups.m

clc
clear
close all

%% Load previous reactor matching results

project = currentProject;

processedDir = fullfile(project.RootFolder, ...
    'data', 'processed');

load(fullfile(processedDir, ...
    'reactor_matching_groups.mat'));

%% Define manually verified reactor relationships

manualPairs = [
    "France::Saint-Alban 1-2",      "France::St-Alban-1";
    "France::Saint-Alban 1-2",      "France::St-Alban-2";
    "France::Saint-Laurent B 1-2",  "France::St-Laurent B-1";
    "France::Saint-Laurent B 1-2",  "France::St-Laurent B-2";
    "Slovakia::Bohunice A",        "Slovakia::Bohunice A1";
    "Slovakia::Bohunice B 1-4",    "Slovakia::Bohunice-1";
    "Slovakia::Bohunice B 1-4",    "Slovakia::Bohunice-2";
    "Slovakia::Bohunice B 1-4",    "Slovakia::Bohunice-3";
    "Slovakia::Bohunice B 1-4",    "Slovakia::Bohunice-4";
    "Spain::Trillo",              "Spain::Trillo-1"
    ];

%% Validate manual matches

for i = 1:size(manualPairs,1)

    reportingID = manualPairs(i,1);
    reactorID = manualPairs(i,2);

    idxE = emissionList.ReportingID == reportingID;
    idxP = reactorList.ReactorID == reactorID;

    % Verify that both identifiers exist uniquely.

    assert(sum(idxE) == 1, ...
        'Invalid reporting ID: %s', reportingID);

    assert(sum(idxP) == 1, ...
        'Invalid reactor ID: %s', reactorID);

    % Verify country consistency.

    assert(emissionList.Country(idxE) ...
        == reactorList.Country(idxP), ...
        'Country mismatch: %s', reportingID);

    % Verify reactor type consistency.

    assert(emissionList.ReactorType(idxE) ...
        == reactorList.ReactorType(idxP), ...
        'Reactor type mismatch: %s', reportingID);

    % Ensure this is a previously unresolved reporting identifier.

    assert(ismember(reportingID, unmatched.ReportingID), ...
        'Reporting ID already matched: %s', reportingID);

end

%% Construct manual crosswalk

manualMap = table( ...
    manualPairs(:,1), ...
    manualPairs(:,2), ...
    repmat("manual", size(manualPairs,1), 1), ...
    'VariableNames', ...
    {'ReportingID','ReactorID','MatchMethod'});

%% Append manual matches to existing crosswalk

reactorMap = [reactorMap; manualMap];

%% Update matching status

idx = ismember(matchTable.ReportingID, ...
    manualMap.ReportingID);

matchTable.MatchMethod(idx) = "manual";

%% Identify remaining unmatched reporting identifiers

unmatched = matchTable( ...
    ~ismember(matchTable.ReportingID, ...
    reactorMap.ReportingID), :);

%% Validate final reactor crosswalk

% Ensure that each reporting-reactor relationship occurs only once.

assert(height(unique(reactorMap(:, ...
    {'ReportingID','ReactorID'}))) == height(reactorMap), ...
    'Duplicate reporting-reactor relationships detected.');

% Ensure that all emission reporting identifiers have been matched.

assert(isempty(unmatched), ...
    'Unresolved emission reporting identifiers remain.');

%% Sort final crosswalk

reactorMap = sortrows(reactorMap, ...
    {'ReportingID','ReactorID'});

%% Display manual matches

disp(manualMap)

%% Final reactor matching summary

fprintf('\nFinal reactor matching summary:\n\n');

fprintf('Unique electricity reactors : %d\n', ...
    height(reactorList));

fprintf('Unique emission identifiers : %d\n', ...
    height(emissionList));

fprintf('Exact matches               : %d\n', ...
    sum(matchTable.MatchMethod == "exact"));

fprintf('Normalized matches          : %d\n', ...
    sum(matchTable.MatchMethod == "normalized"));

fprintf('Group matches               : %d\n', ...
    sum(matchTable.MatchMethod == "group"));

fprintf('Manual matches              : %d\n', ...
    sum(matchTable.MatchMethod == "manual"));

fprintf('Unmatched identifiers       : %d\n', ...
    height(unmatched));

fprintf('Total crosswalk relationships: %d\n', ...
    height(reactorMap));

fprintf('Unique reactors matched      : %d\n', ...
    numel(unique(reactorMap.ReactorID)));

%% Save final reactor matching results

save(fullfile(processedDir, ...
    'reactor_matching_final.mat'), ...
    'reactorList', 'emissionList', 'matchTable', ...
    'reactorMap', 'unmatched', 'manualMap');