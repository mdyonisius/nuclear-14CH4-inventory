%% Description
% Plot annual nuclear 14CH4 emissions for 2010-2025.
%
% Global total:
%   Shaded contributions by reactor type.
%
% PWR, VVER and BWR:
%   Shaded contributions by emission estimation method.
%
% Historical emissions (2010-2023) are shown with a solid
% black line and projected emissions (2024-2025) with a
% dashed black line.
%
% Input:
%   data/processed/gaseous_emissions_full.mat
%
% Output:
%   figures/annual_emissions_total_2025.fig/.png
%   figures/annual_emissions_PWR_2025.fig/.png
%   figures/annual_emissions_VVER_2025.fig/.png
%   figures/annual_emissions_BWR_2025.fig/.png
%
% Units:
%   Annual emissions: TBq/yr
%
% Assumptions and limitations:
%   Organic 14C emissions are used as a proxy for 14CH4.
%   Emissions are aggregated by original reporting year.
%   Shaded areas represent additive emission contributions,
%   not uncertainty intervals.
%   Forward emissions are projected using effective EFs.
%   PHWR emissions are excluded.
%
% Dependencies:
%   merge_full_inventory.m

clc
clear
close all

%% Load inventory

project = currentProject;

processedDir = fullfile(project.RootFolder, ...
    'data','processed');

figureDir = fullfile(project.RootFolder,'figures');

if ~isfolder(figureDir)
    mkdir(figureDir);
end

load(fullfile(processedDir, ...
    'gaseous_emissions_full.mat'), ...
    'mergedEmissions');

M = mergedEmissions;

years = (2010:2025)';

%% Define reactor types and colors

reactorTypes = [
    "PWR"
    "VVER"
    "BWR"
    "HWGCR"
    ];

reactorColors = [
    0.25  0.50  0.75  % PWR
    0.85  0.40  0.25  % VVER
    0.30  0.65  0.45  % BWR
    0.60  0.60  0.60  % HWGCR
    ];

%% Define estimation methods

methods = [
    "reported"
    "historical_ER"
    "country_ER"
    "global_ER"
    "historical_EF"
    "country_EF"
    "global_EF"
    "effective_individual_EF"
    "effective_group_EF"
    "effective_sister_EF"
    ];

methodLabels = [
    "Reported"
    "Historical ER"
    "Country ER"
    "Global ER"
    "Historical EF"
    "Country EF"
    "Global EF"
    "Effective individual EF"
    "Effective group EF"
    "Effective sister EF"
    ];

%% Define estimation method colors

% Reported: gray
% ER reconstruction: blue
% EF reconstruction: orange/red
% Forward projection: green

methodColors = [
    0.55  0.55  0.55  % Reported
    0.70  0.85  0.95  % Historical ER
    0.40  0.65  0.85  % Country ER
    0.15  0.35  0.65  % Global ER
    1.00  0.85  0.60  % Historical EF
    0.95  0.60  0.30  % Country EF
    0.80  0.25  0.20  % Global EF
    0.65  0.85  0.65  % Effective individual EF
    0.30  0.65  0.40  % Effective group EF
    0.10  0.35  0.20  % Effective sister EF
    ];

%% Aggregate global emissions by reactor type

A = zeros(numel(years),numel(reactorTypes));

for i = 1:numel(years)

    for j = 1:numel(reactorTypes)

        idx = M.Year == years(i) ...
            & M.ReactorType == reactorTypes(j);

        A(i,j) = sum(M.C14_org_GBq(idx))/1000;

    end

end

%% Verify global emission accounting

assert(abs(sum(A,'all') ...
    - sum(M.C14_org_GBq)/1000) < 1e-8, ...
    'Global emission accounting inconsistent.');

%% Plot global emissions

plotEmissions(years,A,reactorTypes,reactorColors, ...
    'Global nuclear ^{14}CH_4 emissions', ...
    fullfile(figureDir,'annual_emissions_total_2025'));

%% Plot emissions by reactor type

for k = 1:3

    reactorType = reactorTypes(k);

    D = M(M.ReactorType == reactorType,:);

    B = zeros(numel(years),numel(methods));

    for i = 1:numel(years)

        for j = 1:numel(methods)

            idx = D.Year == years(i) ...
                & D.EmissionMethod == methods(j);

            B(i,j) = sum(D.C14_org_GBq(idx))/1000;

        end

    end

    %% Verify emission accounting

    assert(all(abs(sum(B,2)-A(:,k)) < 1e-8), ...
        'Reactor-type emission accounting inconsistent.');

    %% Generate plot

    plotEmissions(years,B,methodLabels,methodColors, ...
        reactorType + " nuclear ^{14}CH_4 emissions", ...
        fullfile(figureDir, ...
        "annual_emissions_" + reactorType + "_2025"));

end

%% Display annual emission summary

annualSummary = table( ...
    years,A(:,1),A(:,2),A(:,3),A(:,4),sum(A,2), ...
    'VariableNames',{
    'Year'
    'PWR_TBq'
    'VVER_TBq'
    'BWR_TBq'
    'HWGCR_TBq'
    'Total_TBq'
    });

fprintf('\nAnnual emissions (TBq/yr):\n\n');

disp(annualSummary);

%% Local function: Stacked area emission plot

function plotEmissions(years,A,labels,colors, ...
    plotTitle,filename)

    total = sum(A,2);

    %% Remove categories with no contribution

    active = any(A > 0,1);

    A = A(:,active);
    labels = labels(active);
    colors = colors(active,:);

    %% Create figure

    fig = figure('Color','w', ...
        'Position',[100 100 1200 550]);

    hold on

    %% Plot stacked shaded contributions

    h = area(years,A);

    for j = 1:size(A,2)

        h(j).FaceColor = colors(j,:);
        h(j).FaceAlpha = 0.75;
        h(j).EdgeColor = 'none';

    end

    %% Define historical and projected periods

    historical = years <= 2023;

    % Include 2023 to connect the projected line
    % continuously to the historical line.

    projected = years >= 2023;

    %% Plot historical total

    p1 = plot(years(historical), ...
        total(historical),'k-', ...
        'LineWidth',2.5);

    %% Plot projected total

    p2 = plot(years(projected), ...
        total(projected),'k--', ...
        'LineWidth',2.5);

    %% Mark projection boundary

    xline(2023.5,':', ...
        'Color',[0.35 0.35 0.35], ...
        'LineWidth',1.2, ...
        'HandleVisibility','off');

    %% Format axes

    title(plotTitle);

    xlabel('Year');

    ylabel('^{14}CH_4 emissions (TBq yr^{-1})');

    xlim([2010 2025]);

    ylim([0 max(total)*1.15]);

    xticks(2010:1:2025);

    xtickangle(45);

    set(gca, ...
        'FontSize',14, ...
        'LineWidth',1.2, ...
        'TickDir','out', ...
        'Layer','top');

    box on

    %% Legend

    legend([p1;p2;h(:)], ...
        ["Historical total"; ...
         "Projected total"; ...
         labels(:)], ...
        'Location','eastoutside', ...
        'Box','off');

    %% Save figures

    savefig(fig,filename + ".fig");

    exportgraphics(fig,filename + ".png", ...
        'Resolution',300);

end