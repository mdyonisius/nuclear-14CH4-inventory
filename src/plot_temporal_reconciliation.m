%% Description
% Graphically validate the temporal reconciliation of gaseous
% radiocarbon emissions.
%
% Generate four diagnostic figures:
%
%   1. Annual versus summed subannual organic emissions.
%   2. Global annual activity before and after reconciliation.
%   3. Contribution of each reporting resolution to annual emissions.
%   4. Selected reactor emission time series illustrating transitions
%      between annual and higher-resolution reporting.
%
% The pre-reconciliation reference excludes redundant subannual
% records to avoid double counting.
%
% Individual reactor time series are expressed as annualized
% emission rates to facilitate comparison across reporting resolutions.
%
% Weekly time coordinates are expressed as nominal fractions of
% the reporting year for visualization only. Exact weekly-to-daily
% allocation is handled separately.
%
% Input:
%   data/processed/temporal_overlaps.mat
%   data/processed/gaseous_emissions_reconciled.mat
%
% Output:
%   figures/temporal_activity_agreement.fig and .png
%   figures/temporal_annual_conservation.fig and .png
%   figures/temporal_resolution_contribution.fig and .png
%   figures/temporal_reactor_examples.fig and .png
%
% Units:
%   Emissions : GBq or TBq per reporting period.
%   Annualized emission rates : GBq/yr.
%
% No emission values are modified.
%
% Dependencies:
%   audit_temporal_overlaps.m
%   reconcile_temporal_emissions.m

clc
clear
close all

%% Load processed data

project = currentProject;
rootDir = project.RootFolder;

processedDir = fullfile(rootDir, 'data', 'processed');
figureDir = fullfile(rootDir, 'figures');

if ~isfolder(figureDir)
    mkdir(figureDir);
end

load(fullfile(processedDir, ...
    'temporal_overlaps.mat'), 'temporalRecords');

load(fullfile(processedDir, ...
    'gaseous_emissions_reconciled.mat'), ...
    'emissions', 'reconciliationLog');

%% Construct non-overlapping reference inventory

replacementRows = vertcat( ...
    reconciliationLog.ReplacementOriginalRows{:});

reference = temporalRecords( ...
    ~ismember(temporalRecords.OriginalRow, ...
    replacementRows),:);

%% Define plotting parameters

years = (2010:2023)';

resolutions = ["annual"; "quarterly"; "monthly"; "weekly"];

colors = [
    0.55 0.55 0.55
    0.20 0.45 0.75
    0.20 0.65 0.40
    0.60 0.35 0.75
    ];

%% Figure 1: Annual-subannual activity agreement

fig = figure('Color','w', ...
    'Position',[100 100 850 750]);

hold on

x = reconciliationLog.Annual_org_GBq;

y = reconciliationLog.Replacement_org_GBq;

lim = max([x;y]) * 1.05;

plot([0 lim], [0 lim], 'k--', ...
    'LineWidth',1.5, ...
    'DisplayName','1:1 line');

countries = unique(reconciliationLog.Country);

countryColors = lines(numel(countries));

for i = 1:numel(countries)

    idx = reconciliationLog.Country == countries(i);

    scatter(x(idx), y(idx), 35, ...
        countryColors(i,:), 'filled', ...
        'DisplayName',countries(i));

end

xlabel('Annual organic emissions (GBq)');
ylabel('Summed subannual organic emissions (GBq)');

title('Annual-subannual emission agreement');

axis square
xlim([0 lim]);
ylim([0 lim]);

legend('Location','southeast');

grid on
box on

hold off

saveFigure(fig, figureDir, ...
    "temporal_activity_agreement");

%% Calculate annual emissions before and after reconciliation

annualReference = nan(numel(years),1);

annualReconciled = nan(numel(years),1);

resolutionActivity = zeros(numel(years), ...
    numel(resolutions));

for i = 1:numel(years)

    idx = reference.Year == years(i);

    annualReference(i) = sum( ...
        reference.C14_org_GBq(idx));

    idx = emissions.Year == years(i);

    annualReconciled(i) = sum( ...
        emissions.C14_org_GBq(idx));

    for j = 1:numel(resolutions)

        idx = emissions.Year == years(i) ...
            & emissions.Resolution == resolutions(j);

        resolutionActivity(i,j) = sum( ...
            emissions.C14_org_GBq(idx));

    end

end

annualDifference = ...
    annualReconciled - annualReference;

%% Figure 2: Annual activity conservation

fig = figure('Color','w', ...
    'Position',[100 100 1100 750]);

tiledlayout(2,1, ...
    'TileSpacing','compact', ...
    'Padding','compact');

%% Annual emissions

nexttile

hold on

plot(years, annualReference ./ 1000, ...
    'ko-', ...
    'LineWidth',1.5, ...
    'DisplayName','Annual-equivalent reference');

plot(years, annualReconciled ./ 1000, ...
    'r--', ...
    'LineWidth',1.5, ...
    'DisplayName','Reconciled inventory');

ylabel('Organic emissions (TBq/yr)');

title('Global reported and ER-estimated organic emissions');

legend('Location','best');

xlim([2010 2023]);

grid on
box on

hold off

%% Activity residual

nexttile

bar(years, annualDifference .* 1000);

yline(0,'k-');

xlabel('Reporting year');
ylabel('Activity difference (MBq)');

title('Reconciled minus annual-equivalent reference');

xlim([2009.5 2023.5]);

grid on
box on

saveFigure(fig, figureDir, ...
    "temporal_annual_conservation");

%% Figure 3: Emission contribution by reporting resolution

fig = figure('Color','w', ...
    'Position',[100 100 1100 800]);

tiledlayout(2,1, ...
    'TileSpacing','compact', ...
    'Padding','compact');

%% Absolute contribution

nexttile

b = bar(years, resolutionActivity ./ 1000, ...
    'stacked');

for j = 1:numel(resolutions)

    b(j).FaceColor = colors(j,:);

end

ylabel('Organic emissions (TBq/yr)');

title('Annual emissions by reporting resolution');

legend(resolutions, ...
    'Location','northwest');

xlim([2009.5 2023.5]);

grid on
box on

%% Relative contribution

nexttile

totalActivity = sum(resolutionActivity,2);

relativeActivity = ...
    100 .* resolutionActivity ./ totalActivity;

b = bar(years, relativeActivity, 'stacked');

for j = 1:numel(resolutions)

    b(j).FaceColor = colors(j,:);

end

xlabel('Reporting year');
ylabel('Emission contribution (%)');

title('Fraction of emissions by reporting resolution');

ylim([0 100]);
xlim([2009.5 2023.5]);

grid on
box on

saveFigure(fig, figureDir, ...
    "temporal_resolution_contribution");

%% Figure 4: Selected reactor emission time series

% Select representative examples of quarterly, monthly,
% weekly, and grouped-to-individual reporting transitions.

ukReactors = unique(emissions.Reactor( ...
    emissions.Country == "United Kingdom" ...
    & emissions.ReactorType == "PWR"));

exampleCountries = [
    "France"
    "United Kingdom"
    "Hungary"
    "Sweden"
    ];

exampleReactors = {
    "Gravelines 1-6"
    ukReactors
    "Paks 1-4"
    ["Ringhals 2-4","Ringhals 2", ...
     "Ringhals 3","Ringhals 4"]
    };

exampleTitles = [
    "Gravelines, France"
    "United Kingdom PWR"
    "Paks, Hungary"
    "Ringhals 2-4, Sweden"
    ];

fig = figure('Color','w', ...
    'Position',[100 100 1250 950]);

tiledlayout(4,1, ...
    'TileSpacing','compact', ...
    'Padding','compact');

for i = 1:numel(exampleCountries)

    ax = nexttile;

    hold(ax,'on');

    %% Select reconciled records

    idx = emissions.Country == exampleCountries(i) ...
        & ismember(emissions.Reactor, ...
        exampleReactors{i});

    S = emissions(idx,:);

    %% Select annual-equivalent reference records

    idx = reference.Country == exampleCountries(i) ...
        & ismember(reference.Reactor, ...
        exampleReactors{i});

    R = reference(idx,:);

    %% Plot annual reference and higher-resolution emissions

    for j = 1:numel(years)

        yr = years(j);

        Y = S(S.Year == yr,:);

        A = R(R.Year == yr,:);

        if isempty(Y)
            continue
        end

        %% Plot annual-equivalent reference

        if ~isempty(A)

            annualOrg = sum(A.C14_org_GBq);

            plot(ax, [yr yr+1], ...
                [annualOrg annualOrg], ...
                'k--', ...
                'LineWidth',1.2, ...
                'HandleVisibility','off');

        end

        %% Determine reporting resolution

        r = unique(Y.Resolution);

        assert(numel(r) == 1, ...
            'Unexpected mixed reporting resolutions.');

        switch r

            case "annual"

                nPeriods = 1;
                period = ones(height(Y),1);

            case "quarterly"

                nPeriods = 4;
                period = Y.Month ./ 3;

            case "monthly"

                nPeriods = 12;
                period = Y.Month;

            case "weekly"

                nPeriods = max(Y.Week);
                period = Y.Week;

        end

        %% Aggregate emissions within each reporting period

        periodOrg = accumarray( ...
            period, Y.C14_org_GBq, ...
            [nPeriods 1], @sum, 0);

        %% Convert to nominal annualized emission rates

        annualizedOrg = periodOrg .* nPeriods;

        edges = yr + (0:nPeriods)' ./ nPeriods;

        %% Plot emission rate over reporting periods

        c = colors(resolutions == r,:);

        stairs(ax, edges, ...
            [annualizedOrg; annualizedOrg(end)], ...
            'Color',c, ...
            'LineWidth',1.3, ...
            'HandleVisibility','off');

    end

    %% Construct legend

    plot(ax, NaN, NaN, 'k--', ...
        'LineWidth',1.2, ...
        'DisplayName','Annual reference');

    for j = 1:numel(resolutions)

        if any(S.Resolution == resolutions(j))

            plot(ax, NaN, NaN, ...
                'Color',colors(j,:), ...
                'LineWidth',1.5, ...
                'DisplayName',resolutions(j));

        end

    end

    title(ax, exampleTitles(i));

    ylabel(ax,'GBq/yr');

    legend(ax,'Location','best');

    xlim(ax,[2010 2024]);

    grid(ax,'on');
    box(ax,'on');

    hold(ax,'off');

end

xlabel('Reporting year');

saveFigure(fig, figureDir, ...
    "temporal_reactor_examples");

%% Display annual activity summary

annualSummary = table(years, ...
    annualReference ./ 1000, ...
    annualReconciled ./ 1000, ...
    annualDifference .* 1000, ...
    'VariableNames', { ...
    'Year', ...
    'Reference_TBq', ...
    'Reconciled_TBq', ...
    'Difference_MBq'});

disp(annualSummary);

fprintf('\nTemporal reconciliation figures saved.\n');

%% Local function: Save figures

function saveFigure(fig, figureDir, filename)

    savefig(fig, ...
        fullfile(figureDir, filename + ".fig"));

    exportgraphics(fig, ...
        fullfile(figureDir, filename + ".png"), ...
        'Resolution',300);

end