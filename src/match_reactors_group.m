%% Description
% Match grouped gaseous 14C emission reporting identifiers to individual
% reactors in the electricity production inventory.
%
% Gaseous emissions are frequently reported collectively for several
% reactors at the same nuclear power plant, whereas electricity production
% is reported separately for each reactor.
%
% Methodology:
%   Expand numerical and alphabetical reactor ranges into individual
%   reactor names and match each member using normalized names, country,
%   and reactor type.
%
%   Accept a group match only when every member of the group can be
%   uniquely identified in the electricity production inventory.
%
%   Construct a crosswalk containing both one-to-one and one-to-many
%   relationships between emission reporting IDs and reactor IDs.
%
% Input:
%   data/processed/reactor_matching.mat
%
% Output:
%   data/processed/reactor_matching_groups.mat
%
%   reactorList  : Reference electricity reactor identifiers.
%   emissionList : Gaseous emission reporting identifiers.
%   matchTable   : Updated matching status for each reporting entity.
%   reactorMap   : Crosswalk linking reporting IDs to reactor IDs.
%   unmatched    : Remaining unresolved reporting identifiers.
%
% Assumptions:
%   Numerical and alphabetical ranges are inclusive.
%   Country and reactor type must agree for every group member.
%
% Limitations:
%   Naming exceptions are retained for subsequent manual matching.
%   No emission values are divided, duplicated, or aggregated.
%   Overlapping reporting entities are retained at this stage.
%
% Dependencies:
%   match_reactors.m

clc
clear
close all

%% Load preliminary reactor matching results

project = currentProject;

processedDir = fullfile(project.RootFolder, ...
    'data', 'processed');

load(fullfile(processedDir, 'reactor_matching.mat'));

%% Initialize reactor crosswalk

% Retain previously established one-to-one matches.

idx = ismember(matchTable.MatchMethod, ...
    ["exact", "normalized"]);

reactorMap = matchTable(idx, ...
    {'ReportingID','ReactorID','MatchMethod'});

%% Define name normalization

normalizeName = @(x) regexprep( ...
    lower(strtrim(x)), '[\s_-]+', '');

%% Match grouped reactor identifiers

for i = 1:height(matchTable)

    if matchTable.MatchMethod(i) ~= "unmatched"
        continue
    end

    name = char(matchTable.Reactor(i));

    % Identify numerical or alphabetical reactor ranges.
    % Examples: Forsmark 1-3 and Gundremmingen B-C.

    tokens = regexp(name, ...
        '^(.+?)\s+(\d+|[A-Za-z])\s*-\s*(\d+|[A-Za-z])$', ...
        'tokens', 'once');

    if isempty(tokens)
        continue
    end

    baseName = string(tokens{1});
    first = tokens{2};
    last = tokens{3};

    %% Expand reactor range

    if all(isstrprop(first, 'digit')) ...
            && all(isstrprop(last, 'digit'))

        members = string(str2double(first):str2double(last));

    elseif all(isstrprop(first, 'alpha')) ...
            && all(isstrprop(last, 'alpha'))

        members = string(cellstr((upper(first):upper(last)).'));

    else

        continue

    end

    if numel(members) < 2
        continue
    end

    %% Match individual group members

    matchedRows = nan(numel(members),1);

    for j = 1:numel(members)

        candidate = baseName + "-" + members(j);

        idx = reactorList.Country == matchTable.Country(i) ...
            & reactorList.ReactorType == matchTable.ReactorType(i) ...
            & reactorList.NormalizedName == normalizeName(candidate);

        if sum(idx) == 1
            matchedRows(j) = find(idx);
        end

    end

    %% Accept only complete and unique group matches

    if any(isnan(matchedRows))
        continue
    end

    if numel(unique(matchedRows)) ~= numel(members)
        continue
    end

    n = numel(matchedRows);

    newMatches = table( ...
        repmat(matchTable.ReportingID(i), n, 1), ...
        reactorList.ReactorID(matchedRows), ...
        repmat("group", n, 1), ...
        'VariableNames', ...
        {'ReportingID','ReactorID','MatchMethod'});

    reactorMap = [reactorMap; newMatches];

    matchTable.MatchMethod(i) = "group";

end

%% Identify remaining unmatched reporting entities

unmatched = matchTable( ...
    ~ismember(matchTable.ReportingID, ...
    reactorMap.ReportingID), :);

%% Validate crosswalk

assert(height(unique(reactorMap(:, ...
    {'ReportingID','ReactorID'}))) == height(reactorMap), ...
    'Duplicate reporting-reactor relationships detected.');

%% Display grouped reactor matches

disp(reactorMap(reactorMap.MatchMethod == "group", :));

%% Matching summary

fprintf('\nReactor matching summary:\n\n');

fprintf('Unique emission identifiers : %d\n', ...
    height(emissionList));

fprintf('Exact matches               : %d\n', ...
    sum(matchTable.MatchMethod == "exact"));

fprintf('Normalized matches          : %d\n', ...
    sum(matchTable.MatchMethod == "normalized"));

fprintf('Group matches               : %d\n', ...
    sum(matchTable.MatchMethod == "group"));

fprintf('Unmatched identifiers       : %d\n', ...
    height(unmatched));

%% Display remaining unmatched identifiers

disp(unmatched(:, {'Country','Reactor','ReactorType'}));

%% Save updated matching results

save(fullfile(processedDir, 'reactor_matching_groups.mat'), ...
    'reactorList', 'emissionList', 'matchTable', ...
    'reactorMap', 'unmatched');