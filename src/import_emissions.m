%% Description
% Import and consolidate raw gaseous 14C emission data from the
% Laemmel et al. Zenodo inventory into a standardized MATLAB table.
%
% Harmonize column names and temporal resolution across source files,
% preserve missing values, and retain source file information.
%
% All available years and reactor types are retained. No filtering,
% deduplication, aggregation, or emission estimation is performed.
%
% Output: data/processed/gaseous_emissions.mat

clc
clear
close all

%% Define directories

project = currentProject;
rootDir = project.RootFolder;

rawDir = fullfile(rootDir, 'data', 'raw', ...
    'gaseous_emissions_2023');

processedDir = fullfile(rootDir, 'data', 'processed');

%% Identify CSV files

files = dir(fullfile(rawDir, '*.csv'));

assert(~isempty(files), 'No CSV files found.');

%% Import all gaseous emissions data

emissions = table();

for i = 1:numel(files)

    filename = files(i).name;
    filepath = fullfile(files(i).folder, filename);

    % Import CSV file
    opts = detectImportOptions(filepath, 'Delimiter', ';');

    opts = setvartype(opts, ...
        {'Country','Reactor','ReactorType','Comments'}, ...
        'string');

    numericVars = intersect(opts.VariableNames, ...
        {'Year','Month','Week','C14_tot_GBq', ...
        'C14_inorg_GBq','C14_org_GBq'});

    opts = setvartype(opts, numericVars, 'double');
    opts = setvaropts(opts, numericVars, ...
        'TreatAsMissing', {'NA'});

    T = readtable(filepath, opts);

    % Harmonize missing temporal columns
    if ~ismember('Month', T.Properties.VariableNames)
        T.Month = nan(height(T), 1);
    end

    if ~ismember('Week', T.Properties.VariableNames)
        T.Week = nan(height(T), 1);
    end

    % Identify original temporal resolution
    if contains(filename, '_weekly_')
        resolution = "weekly";
    elseif contains(filename, '_monthly_')
        resolution = "monthly";
    elseif contains(filename, '_quarterly_')
        resolution = "quarterly";
    elseif contains(filename, '_annual_')
        resolution = "annual";
    else
        error('Unknown resolution: %s', filename);
    end

    T.Resolution = repmat(resolution, height(T), 1);
    T.SourceFile = repmat(string(filename), height(T), 1);

    % Standardize column order
    T = T(:, {'Country','Reactor','ReactorType', ...
        'Year','Month','Week','Resolution', ...
        'C14_tot_GBq','C14_inorg_GBq','C14_org_GBq', ...
        'Comments','SourceFile'});

    % Concatenate tables
    emissions = [emissions; T];

    fprintf('Imported %d rows: %s\n', height(T), filename);

end

%% Save processed data

save(fullfile(processedDir, 'gaseous_emissions.mat'), ...
    'emissions');

fprintf('\nTotal files imported: %d\n', numel(files));
fprintf('Total records imported: %d\n', height(emissions));