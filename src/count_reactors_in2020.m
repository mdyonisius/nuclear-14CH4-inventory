clc
clear
close all

%% Load electricity production data

project = currentProject;

load(fullfile(project.RootFolder, 'data', 'processed', ...
    'electricity_production.mat'));

%% Select year and reactor types

types = ["PWR"; "VVER"; "BWR"; "HWGCR"];

T = electricity(electricity.Year == 2020 ...
    & ismember(electricity.ReactorType, types), :);

%% Count unique reactors by type

N = zeros(numel(types),1);

for i = 1:numel(types)

    idx = T.ReactorType == types(i);

    N(i) = height(unique(T(idx, {'Country','Site'})));

end

%% Display results

disp(table(types, N, ...
    'VariableNames', {'ReactorType','NumberOfReactors'}));

fprintf('Total unique reactors: %d\n', sum(N));