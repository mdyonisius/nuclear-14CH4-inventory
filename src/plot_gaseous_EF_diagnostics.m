%% Description
% Diagnose geographic and temporal differences in PWR emission
% factors for total gaseous and organic 14C during 2010-2023.
%
% Compare France, China, South Korea, and the USA to determine
% whether low organic EF originates from low total gaseous
% emissions or from the adopted organic emission ratio (ER).
%
% Input:
%   data/processed/gaseous_emissions_reconciled.mat
%   data/processed/reactor_EF.mat
%
% Output:
%   figures/gaseous_EF_country_timeseries.fig and .png
%   figures/gaseous_EF_reactor_timeseries.fig and .png
%   data/processed/gaseous_EF_diagnostics.mat
%
% Units:
%   Emissions   : GBq
%   Electricity : GWh
%   Plotted EF  : GBq/GWyr
%
% Assumptions and limitations:
%   Total gaseous emissions are taken from reported totals,
%   or calculated from originally quantified components.
%   Missing totals are not reconstructed using assumed ER.
%   Total and organic EF are compared using identical
%   emission-electricity pairs.
%   Reported totals are not necessarily directly measured.
%   No EF-generated emissions are included.
%   No emissions are modified.
%
% Dependencies:
%   reconcile_temporal_emissions.m
%   audit_reactor_EF.m

clc
clear
close all

%% Load processed data

project = currentProject;

processedDir = fullfile(project.RootFolder, ...
    'data','processed');

figureDir = fullfile(project.RootFolder,'figures');

if ~isfolder(figureDir)
    mkdir(figureDir);
end

load(fullfile(processedDir, ...
    'gaseous_emissions_reconciled.mat'), ...
    'emissions');

load(fullfile(processedDir, ...
    'reactor_EF.mat'),'annualEF');

%% Define parameters

countries = [
    "France"
    "China"
    "Korea South"
    "USA"
    ];

countryLabels = [
    "France"
    "China"
    "South Korea"
    "USA"
    ];

years = (2010:2023).';

GWh_per_GWyr = 8760;

referenceEF = 259; % Organic EF benchmark

%% Select PWR emission records

T = emissions( ...
    emissions.ReactorType == "PWR" ...
    & ismember(emissions.Country,countries) ...
    & ismember(emissions.Year,years),:);

T.ReportingID = T.Country + "::" + T.Reactor;

%% Identify usable total gaseous emissions

T.TotalForAudit_GBq = nan(height(T),1);

T.TotalSource = repmat("unavailable",height(T),1);

%% Priority 1: Explicitly reported total gaseous 14C

idx = isfinite(T.C14_tot_GBq) ...
    & T.C14_tot_GBq >= 0;

T.TotalForAudit_GBq(idx) = ...
    T.C14_tot_GBq(idx);

T.TotalSource(idx) = "reported_total";

%% Priority 2: Sum of originally quantified components

% Do not use ER-reconstructed components to infer total emissions.

idx = isnan(T.C14_tot_GBq) ...
    & T.ER_method == "not_applied" ...
    & isfinite(T.C14_org_GBq) ...
    & isfinite(T.C14_inorg_GBq) ...
    & T.C14_org_GBq >= 0 ...
    & T.C14_inorg_GBq >= 0;

T.TotalForAudit_GBq(idx) = ...
    T.C14_org_GBq(idx) + T.C14_inorg_GBq(idx);

T.TotalSource(idx) = "reported_components";

%% Aggregate emissions to annual reporting-entity level

[G,S] = findgroups(T(:,{'ReportingID','Year'}));

S.Annual_total_GBq = splitapply( ...
    @sum,T.TotalForAudit_GBq,G);

S.Annual_org_check_GBq = splitapply( ...
    @sum,T.C14_org_GBq,G);

S.N_records = splitapply( ...
    @numel,T.Year,G);

S.N_total_missing = splitapply( ...
    @sum,~isfinite(T.TotalForAudit_GBq),G);

S.N_reported_total = splitapply( ...
    @sum,T.TotalSource == "reported_total",G);

S.N_reported_components = splitapply( ...
    @sum,T.TotalSource == "reported_components",G);

% If any emission record within an entity-year lacks a usable
% total, exclude that entire entity-year from total EF analysis.
% Do not sum incomplete annual totals.

S.Annual_total_GBq(S.N_total_missing > 0) = NaN;

%% Select existing annual emission-electricity pairs

A = annualEF( ...
    annualEF.ReactorType == "PWR" ...
    & ismember(annualEF.Country,countries) ...
    & ismember(annualEF.Year,years),:);

%% Match annual total emissions to existing EF donors

keyA = A.ReportingID + "::" + string(A.Year);

keyS = S.ReportingID + "::" + string(S.Year);

assert(numel(unique(keyA)) == height(A), ...
    'Duplicate annual EF records.');

[found,loc] = ismember(keyA,keyS);

assert(all(found), ...
    'Annual emission-electricity pair lacks emission records.');

A.Annual_total_GBq = S.Annual_total_GBq(loc);

A.N_total_missing = S.N_total_missing(loc);

A.N_reported_total = S.N_reported_total(loc);

A.N_reported_components = S.N_reported_components(loc);

%% Verify consistency with previous organic EF calculation

orgCheck = S.Annual_org_check_GBq(loc);

assert(all(abs(orgCheck - A.Annual_org_GBq) < ...
    1e-6 + 1e-10 .* abs(A.Annual_org_GBq)), ...
    'Annual organic emission totals are inconsistent.');

%% Calculate annual emission factors

A.EF_total_GWyr = ...
    A.Annual_total_GBq ./ A.Electricity_GWh ...
    .* GWh_per_GWyr;

A.EF_org_GWyr = ...
    A.Annual_org_GBq ./ A.Electricity_GWh ...
    .* GWh_per_GWyr;

A.HasTotalEF = isfinite(A.EF_total_GWyr);

%% Calculate effective organic emission ratio

A.EffectiveER = A.Annual_org_GBq ...
    ./ A.Annual_total_GBq;

A.EffectiveER(A.Annual_total_GBq <= 0) = NaN;

%% Check for organic emissions exceeding total emissions

idx = A.HasTotalEF ...
    & A.Annual_org_GBq > A.Annual_total_GBq + 1e-6;

if any(idx)

    warning('Organic emissions exceed total in %d records.', ...
        sum(idx));

    disp(A(idx,{'Country','Reactor','Year', ...
        'Annual_total_GBq','Annual_org_GBq'}));

end

%% Summarize national annual emission factors

yearSummary = summarizeEF(A,{'Country','Year'});

%% Summarize cumulative national emission factors

countrySummary = summarizeEF(A,{'Country'});

%% Display diagnostic summary

fprintf('\nTotal gaseous and organic PWR EF diagnostics:\n\n');

disp(countrySummary);

fprintf('\nNational annual EF diagnostics:\n\n');

disp(yearSummary);

%% Display total emission coverage

fprintf('\nAnnual emission-electricity pairs: %d\n',height(A));

fprintf('Pairs with usable total emissions: %d\n', ...
    sum(A.HasTotalEF));

fprintf('Pairs without usable total emissions: %d\n', ...
    sum(~A.HasTotalEF));

%% Figure 1: National annual total and organic EF

fig = figure('Color','w', ...
    'Position',[100 100 1200 800]);

tiledlayout(2,2, ...
    'TileSpacing','compact', ...
    'Padding','compact');

colors = [
    0.15 0.15 0.15
    0.15 0.45 0.75
    ];

% Use a common vertical scale for direct country comparison.

ymax = max([
    yearSummary.EF_total_GWyr
    yearSummary.EF_org_GWyr
    yearSummary.EF_org_all_GWyr
    referenceEF
    ],[],'omitnan');

for i = 1:numel(countries)

    nexttile
    hold on

    D = yearSummary( ...
        yearSummary.Country == countries(i),:);

    %% Preserve gaps in annual reporting

    [found,loc] = ismember(years,D.Year);

    totalEF = nan(size(years));
    orgEF = nan(size(years));

    totalEF(found) = D.EF_total_GWyr(loc(found));
    orgEF(found) = D.EF_org_GWyr(loc(found));

    %% Plot national electricity-weighted EF

    plot(years,totalEF,'-o', ...
        'Color',colors(1,:), ...
        'LineWidth',1.8, ...
        'MarkerSize',5, ...
        'DisplayName','Total gaseous ^{14}C');

    plot(years,orgEF,'-o', ...
        'Color',colors(2,:), ...
        'LineWidth',1.8, ...
        'MarkerSize',5, ...
        'DisplayName','Organic ^{14}C');

    %% Organic EF literature benchmark

    yline(referenceEF,'--', ...
        'Color',[0.6 0.3 0.2], ...
        'LineWidth',1.2, ...
        'DisplayName','Organic EF reference: 259');

    %% Format axes

    title(countryLabels(i));

    xlabel('Year');
    ylabel('EF (GBq/GWyr)');

    xlim([2009.5 2023.5]);
    ylim([0 ymax*1.10]);

    xticks(2010:2:2023);

    set(gca,'FontSize',11,'Layer','top');

    legend('Location','best');

    grid on
    box on
    hold off

end

sgtitle('PWR national electricity-weighted emission factors');

saveFigure(fig,figureDir, ...
    "gaseous_EF_country_timeseries");

%% Figure 2: Individual reporting-entity total gaseous EF

fig = figure('Color','w', ...
    'Position',[100 100 1200 800]);

tiledlayout(2,2, ...
    'TileSpacing','compact', ...
    'Padding','compact');

for i = 1:numel(countries)

    nexttile
    hold on

    D = A(A.Country == countries(i) ...
        & A.HasTotalEF,:);

    entities = unique(D.ReportingID);

    %% Plot individual reporting entity time series

    for j = 1:numel(entities)

        R = D(D.ReportingID == entities(j),:);

        ef = nan(size(years));

        [found,loc] = ismember(years,R.Year);

        ef(found) = R.EF_total_GWyr(loc(found));

        plot(years,ef,'-o', ...
            'Color',[0.70 0.70 0.70], ...
            'LineWidth',0.7, ...
            'MarkerSize',3, ...
            'HandleVisibility','off');

    end

    %% Overlay national electricity-weighted total EF

    R = yearSummary( ...
        yearSummary.Country == countries(i),:);

    [found,loc] = ismember(years,R.Year);

    nationalEF = nan(size(years));

    nationalEF(found) = ...
        R.EF_total_GWyr(loc(found));

    plot(years,nationalEF,'-o', ...
        'Color',[0.15 0.35 0.70], ...
        'LineWidth',2.5, ...
        'MarkerFaceColor',[0.15 0.35 0.70], ...
        'DisplayName','National weighted EF');

    % Dummy line for legend.

    plot(NaN,NaN,'-o', ...
        'Color',[0.70 0.70 0.70], ...
        'MarkerSize',3, ...
        'DisplayName','Reporting entity');

    %% Format axes

    title(countryLabels(i));

    xlabel('Year');
    ylabel('Total gaseous EF (GBq/GWyr)');

    xlim([2009.5 2023.5]);

    xticks(2010:2:2023);

    % Independent vertical scales retain extreme annual EF values.

    yl = ylim;
    ylim([0 yl(2)]);

    set(gca,'FontSize',11,'Layer','top');

    legend('Location','best');

    grid on
    box on
    hold off

end

sgtitle('PWR reporting-entity total gaseous ^{14}C emission factors');

saveFigure(fig,figureDir, ...
    "gaseous_EF_reactor_timeseries");

%% Save diagnostic results

save(fullfile(processedDir, ...
    'gaseous_EF_diagnostics.mat'), ...
    'A', ...
    'yearSummary', ...
    'countrySummary');

fprintf('\nGaseous EF diagnostics saved.\n');

%% Local function: Summarize emission factors

function S = summarizeEF(T,groupVars)

    [G,S] = findgroups(T(:,groupVars));

    n = height(S);

    S.N_pairs = zeros(n,1);
    S.N_total_pairs = zeros(n,1);

    S.Electricity_TWh = nan(n,1);
    S.TotalEF_coverage_pct = nan(n,1);

    S.EF_total_GWyr = nan(n,1);
    S.EF_org_GWyr = nan(n,1);
    S.EF_org_all_GWyr = nan(n,1);

    S.EffectiveER_pct = nan(n,1);

    S.N_reported_org = zeros(n,1);
    S.N_ER_estimated_org = zeros(n,1);

    for i = 1:n

        D = T(G == i,:);

        % All organic EF donors.

        S.N_pairs(i) = height(D);

        P_all = sum(D.Electricity_GWh);

        S.Electricity_TWh(i) = P_all/1000;

        S.EF_org_all_GWyr(i) = ...
            sum(D.Annual_org_GBq) ...
            / P_all * 8760;

        %% Restrict to common total-organic emission pairs

        C = D(D.HasTotalEF,:);

        S.N_total_pairs(i) = height(C);

        P = sum(C.Electricity_GWh);

        S.TotalEF_coverage_pct(i) = ...
            100 * P / P_all;

        if isempty(C)
            continue
        end

        total = sum(C.Annual_total_GBq);

        org = sum(C.Annual_org_GBq);

        %% Electricity-weighted emission factors

        S.EF_total_GWyr(i) = total/P * 8760;

        S.EF_org_GWyr(i) = org/P * 8760;

        %% Effective organic emission fraction

        if total > 0

            S.EffectiveER_pct(i) = ...
                100 * org/total;

        end

        %% Organic emission provenance

        S.N_reported_org(i) = ...
            sum(C.IsReportedDonor);

        S.N_ER_estimated_org(i) = ...
            sum(C.IsERestimated);

    end

end

%% Local function: Save figures

function saveFigure(fig,figureDir,filename)

    savefig(fig, ...
        fullfile(figureDir,filename + ".fig"));

    exportgraphics(fig, ...
        fullfile(figureDir,filename + ".png"), ...
        'Resolution',300);

end