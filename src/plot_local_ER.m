%% Description
% Visualize country-specific organic radiocarbon emission ratios (ER)
% and compare them against canonical values from Zazzeri et al. (2018).
%
% The purpose of this script is to identify systematic differences
% in organic 14C speciation among countries and reactor types, and
% highlight potentially anomalous country-specific emission ratios.
%
% Methodology:
%   1. Load country-specific ER statistics previously calculated
%      using original annual gaseous emission records (2010-2023).
%
%   2. Generate separate figures for PWR and BWR reactors.
%
%   3. Display country-specific mean ER with error bars representing
%      one standard deviation of total empirical variability,
%      including both interannual and between-reactor variability.
%
%   4. Compare country-specific ER against canonical literature values:
%
%         PWR : 0.76
%         BWR : 0.05
%
% Input:
%   data/processed/local_ER.mat
%
% Output:
%   Separate MATLAB figures for PWR and BWR emission ratios.
%
% Units:
%   ER and standard deviation are expressed as percentages.
%
% Assumptions and limitations:
%   Error bars represent empirical variability rather than the
%   uncertainty in the country-specific mean.
%
%   Symmetric error bars may extend beyond the physical ER bounds
%   of 0-100%.
%
%   Departures from canonical ER values do not necessarily indicate
%   erroneous emission records.
%
%   USA data are retained for comparison, although their speciation
%   ratios are predominantly based on theoretical estimates.
%
%   VVER and HWGCR are not plotted because canonical reference
%   values have not yet been established for these reactor types.
%
%   No emission values or ER statistics are modified.
%
% Dependencies:
%   audit_reactor_ER.m
%   audit_local_ER.m

clc
clear
close all

%% Load country-specific emission ratios

project = currentProject;

processedDir = fullfile(project.RootFolder, ...
    'data', 'processed');

load(fullfile(processedDir, 'local_ER.mat'));

%% Define canonical emission ratios

types = ["PWR", "BWR"];

canonicalER = [0.76, 0.05];

%% Define figure properties

markerColor = [0.15 0.35 0.65];
referenceColor = [0.80 0.15 0.15];

fontSize = 12;

%% Generate separate figures by reactor type

for i = 1:numel(types)

    %% Select reactor type

    T = countryER(countryER.ReactorType == types(i), :);

    % Sort countries by mean emission ratio.

    T = sortrows(T, 'ER_mean');

    %% Convert emission ratios to percentages

    ER = T.ER_mean .* 100;

    ER_std = T.ER_total_std .* 100;

    referenceER = canonicalER(i) .* 100;

    y = 1:height(T);

    %% Generate figure

    figure('Color', 'w', ...
        'Position', [100 100 850 450], ...
        'Name', char(types(i) + " country-specific ER"));

    hold on
    box on

    %% Plot country-specific ER and total variability

    h1 = errorbar(ER, y, ER_std, 'horizontal', ...
        'o', ...
        'Color', markerColor, ...
        'MarkerFaceColor', markerColor, ...
        'MarkerSize', 8, ...
        'LineWidth', 1.5, ...
        'CapSize', 10);

    %% Plot canonical emission ratio

    h2 = xline(referenceER, '--', ...
        'Color', referenceColor, ...
        'LineWidth', 1.8);

    %% Format axes

    yticks(y);
    yticklabels(T.Country);

    ylim([0.5 height(T)+0.5]);

    set(gca, 'YDir', 'reverse', ...
        'FontSize', fontSize, ...
        'TickDir', 'out', ...
        'LineWidth', 1);

    xlabel('Organic ^{14}C emission ratio (%)');

    title(types(i) + " country-specific emission ratios");

    %% Set horizontal axis limits

    if types(i) == "PWR"

        xlim([0 110]);
        xticks(0:10:110);

    elseif types(i) == "BWR"

        xlim([-20 50]);
        xticks(-20:10:50);

    end

    %% Add grid and legend

    grid on

    legend([h1 h2], ...
        {'Country mean \pm 1\sigma', ...
         sprintf('Zazzeri et al. (2018): %.0f%%', referenceER)}, ...
        'Location', 'best');

    hold off

end

%% Save figures

figureDir = fullfile(project.RootFolder, 'figures');

if ~isfolder(figureDir)
    mkdir(figureDir);
end

filename = "local_ER_" + types(i);

% Save editable MATLAB figure
savefig(gcf, fullfile(figureDir, filename + ".fig"));

% Save high-resolution PNG
exportgraphics(gcf, ...
    fullfile(figureDir, filename + ".png"), ...
    'Resolution', 300);