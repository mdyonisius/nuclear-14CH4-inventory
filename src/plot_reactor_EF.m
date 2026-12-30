%% Description
% Visualize historical organic 14C emission factors by country
% and reactor type for 2010-2023.
%
% Compare electricity-weighted and arithmetic historical EF,
% examine the influence of low electricity production, and
% distinguish reported and ER-estimated emission constraints.
%
% Figures:
%   1. Historical electricity-weighted EF by country.
%   2. Arithmetic versus electricity-weighted EF.
%   3. Annual EF versus relative electricity production.
%
% Input:
%   data/processed/reactor_EF.mat
%
% Output:
%   figures/reactor_EF_by_country.fig and .png
%   figures/reactor_EF_weighting.fig and .png
%   figures/reactor_EF_relative_power.fig and .png
%
% Units:
%   Input EF   : GBq/GWh
%   Plotted EF : GBq/GWyr
%
% Conversion:
%   1 GWyr = 8760 GWh (365-day convention).
%
% Assumptions and limitations:
%   Organic 14C emissions are used as a proxy for 14CH4.
%   Each reporting entity may represent multiple reactors.
%   Zero EF values and low electricity years are retained.
%   The literature reference of 259 GBq/GWyr is shown for
%   comparison only and is not used to constrain EF.
%
% No calibration parameters or processed data are modified.
%
% Dependencies:
%   audit_reactor_EF.m

clc
clear
close all

%% Load data

project = currentProject;

processedDir = fullfile(project.RootFolder, ...
    'data', 'processed');

figureDir = fullfile(project.RootFolder, 'figures');

if ~isfolder(figureDir)
    mkdir(figureDir);
end

load(fullfile(processedDir, 'reactor_EF.mat'), ...
    'annualEF', 'reactorEF');

%% Define plotting parameters

types = ["PWR","BWR","VVER"];

GWh_per_GWyr = 8760;

referenceEF = 259; % GBq/GWyr

showReference = true;

%% Convert EF to GBq/GWyr for plotting

annualEF.EF_plot = ...
    annualEF.EF .* GWh_per_GWyr;

reactorEF.EF_mean_plot = ...
    reactorEF.EF_mean .* GWh_per_GWyr;

reactorEF.EF_weighted_plot = ...
    reactorEF.EF_weighted .* GWh_per_GWyr;

%% Classify reporting entity provenance

reactorEF.Source = repmat("mixed", ...
    height(reactorEF),1);

reactorEF.Source( ...
    reactorEF.N_reported == reactorEF.N_years) = ...
    "reported";

reactorEF.Source( ...
    reactorEF.N_ER_estimated == reactorEF.N_years) = ...
    "ER_estimated";

sources = ["reported","mixed","ER_estimated"];

sourceLabels = [
    "Reported / corrected"
    "Mixed"
    "ER-estimated"
    ];

colors = [
    0.15 0.45 0.75
    0.20 0.60 0.35
    0.85 0.35 0.15
    ];

%% Figure 1: Historical weighted EF by country

fig = figure('Color','w', ...
    'Position',[100 100 1450 750]);

tiledlayout(1,3, ...
    'TileSpacing','compact', ...
    'Padding','compact');

for i = 1:numel(types)

    nexttile
    hold on

    D = reactorEF(reactorEF.ReactorType == types(i),:);

    countries = unique(D.Country);

    [~, countryIndex] = ismember(D.Country, countries);

    %% Apply reproducible vertical jitter

    rng(1);

    jitter = 0.30 .* (rand(height(D),1) - 0.5);

    y = countryIndex + jitter;

    %% Plot reporting entities by emission provenance

    for j = 1:numel(sources)

        idx = D.Source == sources(j);

        scatter(D.EF_weighted_plot(idx), y(idx), ...
            40, colors(j,:), 'filled', ...
            'MarkerFaceAlpha',0.7, ...
            'DisplayName',sourceLabels(j));

    end

    %% Literature reference for PWR

    if types(i) == "PWR" && showReference

        xline(referenceEF,'k--', ...
            'LineWidth',1.5, ...
            'DisplayName','259 GBq/GWyr reference');

    end

    %% Format axes

    yticks(1:numel(countries));
    yticklabels(countries);

    ylim([0.5 numel(countries)+0.5]);

    xmax = max(D.EF_weighted_plot);

    if types(i) == "PWR" && showReference
        xmax = max(xmax, referenceEF);
    end

    xlim([0 xmax*1.10]);

    set(gca, ...
        'YDir','reverse', ...
        'FontSize',11, ...
        'Layer','top');

    xlabel('EF (GBq/GWyr)');
    title(types(i));

    legend('Location','best');

    grid on
    box on
    hold off

end

sgtitle('Historical electricity-weighted EF by country');

saveFigure(fig, figureDir, ...
    "reactor_EF_by_country");

%% Figure 2: Arithmetic versus electricity-weighted EF

fig = figure('Color','w', ...
    'Position',[100 100 1350 450]);

tiledlayout(1,3, ...
    'TileSpacing','compact', ...
    'Padding','compact');

for i = 1:numel(types)

    nexttile
    hold on

    D = reactorEF(reactorEF.ReactorType == types(i),:);

    %% Define common axis limits

    lim = 1.05 * max([
        D.EF_mean_plot
        D.EF_weighted_plot
        ]);

    %% Plot 1:1 reference line

    plot([0 lim],[0 lim],'k--', ...
        'LineWidth',1.2, ...
        'DisplayName','1:1 line');

    %% Plot reporting entities

    for j = 1:numel(sources)

        idx = D.Source == sources(j);

        scatter(D.EF_mean_plot(idx), ...
            D.EF_weighted_plot(idx), ...
            40, colors(j,:), 'filled', ...
            'MarkerFaceAlpha',0.7, ...
            'DisplayName',sourceLabels(j));

    end

    %% Format axes

    axis square

    xlim([0 lim]);
    ylim([0 lim]);

    xlabel('Arithmetic EF (GBq/GWyr)');
    ylabel('Weighted EF (GBq/GWyr)');

    title(types(i));

    set(gca, ...
        'FontSize',11, ...
        'Layer','top');

    legend('Location','best');

    grid on
    box on
    hold off

end

sgtitle('Influence of electricity weighting');

saveFigure(fig, figureDir, ...
    "reactor_EF_weighting");

%% Figure 3: Annual EF versus relative electricity production

fig = figure('Color','w', ...
    'Position',[100 100 1350 450]);

tiledlayout(1,3, ...
    'TileSpacing','compact', ...
    'Padding','compact');

for i = 1:numel(types)

    nexttile
    hold on

    D = annualEF(annualEF.ReactorType == types(i),:);

    %% Reported organic emission donors

    idx = D.IsReportedDonor;

    scatter(D.RelativePower(idx), ...
        D.EF_plot(idx), ...
        25, colors(1,:), ...
        'filled', ...
        'MarkerFaceAlpha',0.5, ...
        'DisplayName','Reported / corrected');

    %% ER-estimated organic emission donors

    idx = D.IsERestimated;

    scatter(D.RelativePower(idx), ...
        D.EF_plot(idx), ...
        25, colors(3,:), ...
        'filled', ...
        'MarkerFaceAlpha',0.5, ...
        'DisplayName','ER-estimated');

    %% Low electricity production threshold

    xline(0.10,'k--', ...
        'LineWidth',1.2, ...
        'DisplayName','10% threshold');

    %% Format axes

    set(gca, ...
        'XScale','log', ...
        'FontSize',11, ...
        'Layer','top');

    xlim([min(D.RelativePower)*0.8 1.1]);

    ylim([0 max(D.EF_plot)*1.05]);

    xlabel('Relative electricity production');
    ylabel('Annual EF (GBq/GWyr)');

    title(types(i));

    legend('Location','best');

    grid on
    box on
    hold off

end

sgtitle('Annual EF versus relative electricity production');

saveFigure(fig, figureDir, ...
    "reactor_EF_relative_power");

%% Display preliminary pooled EF in GBq/GWyr

[G, EFsummary] = findgroups(annualEF(:,{'ReactorType'}));

EFsummary.N_entity_years = splitapply( ...
    @numel, annualEF.EF_plot, G);

EFsummary.EF_mean = splitapply( ...
    @mean, annualEF.EF_plot, G);

EFsummary.EF_median = splitapply( ...
    @median, annualEF.EF_plot, G);

EFsummary.EF_std = splitapply( ...
    @std, annualEF.EF_plot, G);

EFsummary.EF_weighted = splitapply( ...
    @sum, annualEF.Annual_org_GBq, G) ...
    ./ splitapply(@sum, annualEF.Electricity_GWh, G) ...
    .* GWh_per_GWyr;

fprintf('\nPreliminary pooled EF (GBq/GWyr):\n\n');

disp(EFsummary);

fprintf('\nReactor EF figures saved.\n');

%% Local function: Save figures

function saveFigure(fig, figureDir, filename)

    savefig(fig, ...
        fullfile(figureDir, filename + ".fig"));

    exportgraphics(fig, ...
        fullfile(figureDir, filename + ".png"), ...
        'Resolution',300);

end