%% Description
% Calculate country-specific organic radiocarbon emission ratios (ER)
% and characterize their temporal and between-reactor variability
% using the patched gaseous 14C emissions inventory.
%
% This script is the patched counterpart of audit_local_ER.m.
% All statistical methods, weighting conventions, and quality control
% thresholds remain identical to those used in the original analysis
% to allow direct comparison between original and patched statistics.
%
% Scientific rationale:
%   The original annual gaseous emission records for Krsko, Slovenia,
%   yield a mean PWR emission ratio of 0.24994, substantially lower
%   than the canonical PWR value of 0.76 from Zazzeri et al. (2018).
%
%   A methodological decision was made to systematically reverse
%   the organic and inorganic emission components for Krsko.
%   This correction is implemented and documented separately in
%   patch_slovenia_ER.m.
%
%   The correction represents a suspected systematic reversal based
%   on scientific judgment and consistency with literature values,
%   rather than an independently verified source reporting error.
%
%   Country-specific ER statistics provide an intermediate level
%   of information for estimating organic 14C emissions when
%   historical reactor-specific ER values are unavailable.
%
% Methodology:
%   1. Load the patched reactor-specific emission ratios generated
%      by audit_reactor_ER_patched.m.
%
%   2. Group valid annual ER observations by country and reactor
%      type for PWR, BWR, VVER, and HWGCR reactors.
%
%   3. Calculate country-specific mean ER, giving each reporting
%      entity equal statistical weight regardless of the number
%      of valid annual observations.
%
%   4. Partition the observed variance into two components:
%
%         Within-reactor variance:
%           Interannual variability within reporting entities.
%
%         Between-reactor variance:
%           Variability in mean ER among reporting entities.
%
%      The total empirical variance is calculated as the sum
%      of these two variance components.
%
%   5. Screen individual annual ER observations for anomalous
%      values relative to historical reactor-specific emission
%      ratios, excluding the observation being evaluated from
%      its own reference.
%
%   6. Where sufficient reactor-specific observations are
%      unavailable, compare against other reporting entities
%      of the same reactor type within the same country.
%
%   7. Flag potential organic/inorganic reversals by examining
%      whether the complementary ratio (1 - ER) agrees better
%      with the historical or country-specific reference.
%
%   8. Save the patched country-specific statistics and quality
%      control results separately from the original analysis.
%
% Input:
%   data/processed/reactor_ER_patched.mat
%
% Output:
%   data/processed/local_ER_patched.mat
%
%   countryER : Patched country-specific ER statistics, including
%               within-reactor, between-reactor, and total variance.
%
%   flaggedER : Annual emission ratio observations requiring
%               additional manual review.
%
% Units:
%   ER and standard deviation : Dimensionless.
%   ER variance               : Dimensionless squared.
%
% Assumptions:
%   Organic 14C emissions are used as a proxy for 14CH4 emissions.
%
%   Only annual reporting records from 2010 onward are used for
%   emission ratio estimation.
%
%   The systematic reversal of Slovenian organic and inorganic
%   emissions is accepted as a working methodological assumption.
%
%   Each reporting entity receives equal statistical weight,
%   irrespective of the number of annual observations or the
%   magnitude of its gaseous emissions.
%
%   Population-normalized empirical variances are used to obtain
%   an exact within-entity and between-entity variance decomposition.
%
%   Grouped reactor reporting entities remain grouped because
%   individual reactor-specific speciation is unavailable.
%
%   USA data are retained for country-specific ER estimation,
%   despite their reliance on theoretically estimated speciation.
%   Exclusion of USA data from global ER calibration will be
%   considered separately in audit_global_ER.m.
%
% Expected impact of patching:
%   The Slovenian PWR mean ER changes from approximately 0.24994
%   to 0.75006.
%
%   The within-reactor and total empirical standard deviations
%   remain approximately 0.22071 because reversing the emission
%   ratio does not change its variance:
%
%       Var(1 - ER) = Var(ER)
%
%   Country-specific ER statistics for all other countries and
%   reactor types should remain unchanged.
%
%   The quality control results for Slovenia may change following
%   the reversal of its organic and inorganic emission components.
%
% Limitations:
%   Between-reactor variability cannot be independently constrained
%   for countries represented by only one reporting entity.
%
%   The empirical variance decomposition describes the available
%   observations and does not necessarily represent the full
%   physical variability of nuclear 14CH4 emissions.
%
%   Empirical standard deviations represent variability among
%   observations rather than uncertainty in the estimated mean ER.
%
%   Prescribed emission ratios, particularly in the USA, may
%   substantially underestimate actual interannual variability.
%
%   Anomalous ER values may reflect genuine changes in reactor
%   operation, shutdown, decommissioning, emission treatment,
%   or reporting methodology rather than transcription errors.
%
%   Agreement between a reversed ER and its historical reference
%   is not sufficient evidence to establish a reporting error.
%
%   No additional flagged observations are automatically corrected
%   or excluded from the country-specific statistics.
%
%   The Slovenian correction should be revisited if independent
%   speciation measurements or original national reports become
%   available.
%
%   This script does not calculate global ER, electricity-based
%   emission factors (EF), or estimate missing organic emissions.
%
% Data preservation:
%   The original reactor_ER.mat and local_ER.mat files remain
%   unchanged. Patched statistics are saved separately to facilitate
%   sensitivity analysis, methodological comparison, and scientific
%   reproducibility.
%
% Dependencies:
%   import_emissions.m
%   patch_slovenia_ER.m
%   audit_reactor_ER_patched.m
%
% Original analysis:
%   audit_local_ER.m

clc
clear
close all

%% Load reactor-specific emission ratios

project = currentProject;

processedDir = fullfile(project.RootFolder, ...
    'data', 'processed');

load(fullfile(processedDir, 'reactor_ER_patched.mat'));

%% Select valid annual emission ratios

T = annualER(isfinite(annualER.ER), :);

%% Group by country and reactor type

[G, countryER] = findgroups(T(:, ...
    {'Country','ReactorType'}));

n = height(countryER);

%% Initialize country-specific statistics

countryER.N_entities = zeros(n,1);
countryER.N_validER = zeros(n,1);
countryER.N_withVariance = zeros(n,1);

countryER.ER_mean = nan(n,1);

countryER.ER_within_var = nan(n,1);
countryER.ER_between_var = nan(n,1);
countryER.ER_total_var = nan(n,1);

countryER.ER_within_std = nan(n,1);
countryER.ER_between_std = nan(n,1);
countryER.ER_total_std = nan(n,1);

countryER.ER_min = nan(n,1);
countryER.ER_max = nan(n,1);

%% Calculate country-specific emission ratio statistics

for i = 1:n

    S = T(G == i, :);

    % Identify independent reporting entities.

    g = findgroups(S.ReportingID);

    % Calculate statistics for each reporting entity.
    % Population-normalized variance is used here.

    entityMean = splitapply(@mean, S.ER, g);

    entityVar = splitapply(@(x) var(x,1), S.ER, g);

    entityN = splitapply(@numel, S.ER, g);

    %% Bookkeeping

    countryER.N_entities(i) = numel(entityMean);

    countryER.N_validER(i) = height(S);

    countryER.N_withVariance(i) = sum(entityN >= 2);

    %% Country-specific mean ER

    countryER.ER_mean(i) = mean(entityMean);

    %% Within-reactor variance

    withinVar = mean(entityVar);

    %% Between-reactor variance

    betweenVar = var(entityMean,1);

    %% Total empirical variance

    totalVar = withinVar + betweenVar;

    %% Store variance components

    countryER.ER_within_var(i) = withinVar;
    countryER.ER_total_var(i) = totalVar;

    countryER.ER_within_std(i) = sqrt(withinVar);
    countryER.ER_total_std(i) = sqrt(totalVar);

    % Between-reactor variability cannot be assessed
    % when only one reporting entity is available.

    if numel(entityMean) >= 2

        countryER.ER_between_var(i) = betweenVar;

        countryER.ER_between_std(i) = sqrt(betweenVar);

    end

    %% Store range of observed annual emission ratios

    countryER.ER_min(i) = min(S.ER);
    countryER.ER_max(i) = max(S.ER);

end

%% Display country-specific emission ratio statistics

disp(countryER(:, {'Country','ReactorType', ...
    'N_entities','N_validER','ER_mean', ...
    'ER_within_std','ER_between_std','ER_total_std'}));

%% Define preliminary anomaly screening thresholds

% These thresholds are diagnostic and can be adjusted.
%
% minDeviation:
%   Minimum absolute difference between observed and reference ER.
%
% minFlipImprovement:
%   Minimum reduction in absolute deviation if organic and
%   inorganic emission values were hypothetically reversed.

minDeviation = 0.25;

minFlipImprovement = 0.20;

%% Initialize annual ER quality control table

review = T;

n = height(review);

review.ReferenceER = nan(n,1);
review.ReferenceType = strings(n,1);

review.Deviation = nan(n,1);
review.FlippedER = 1 - review.ER;
review.FlipImprovement = nan(n,1);

review.NeedsReview = false(n,1);
review.PossibleSwap = false(n,1);

%% Screen individual annual emission ratios

for i = 1:n

    %% Obtain historical reactor-specific reference

    % Exclude the observation being evaluated to avoid
    % incorporating a potential outlier into its own reference.

    idx = T.ReportingID == review.ReportingID(i) ...
        & T.Year ~= review.Year(i);

    historicalER = T.ER(idx);

    if numel(historicalER) >= 2

        referenceER = median(historicalER);

        referenceType = "reactor";

    else

        %% Obtain country-specific peer reference

        % Exclude the reporting entity being evaluated.

        idx = reactorER.Country == review.Country(i) ...
            & reactorER.ReactorType == review.ReactorType(i) ...
            & reactorER.ReportingID ~= review.ReportingID(i) ...
            & isfinite(reactorER.ER_mean);

        peerER = reactorER.ER_mean(idx);

        if numel(peerER) >= 2

            referenceER = median(peerER);

            referenceType = "country";

        else

            % Insufficient independent reference information.

            continue

        end

    end

    %% Calculate deviation from reference ER

    deviation = abs(review.ER(i) - referenceER);

    flippedDeviation = abs(review.FlippedER(i) ...
        - referenceER);

    flipImprovement = deviation - flippedDeviation;

    %% Store diagnostic results

    review.ReferenceER(i) = referenceER;

    review.ReferenceType(i) = referenceType;

    review.Deviation(i) = deviation;

    review.FlipImprovement(i) = flipImprovement;

    %% Flag anomalous emission ratios

    review.NeedsReview(i) = deviation >= minDeviation;

    %% Flag potential organic/inorganic reversal

    review.PossibleSwap(i) = ...
        review.NeedsReview(i) ...
        & flipImprovement >= minFlipImprovement;

end

%% Extract flagged annual records

flaggedER = review(review.NeedsReview, :);

flaggedER = sortrows(flaggedER, ...
    {'Country','Reactor','Year'});

%% Summarize quality control results

fprintf('\nCountry-specific ER summary:\n\n');

fprintf('Country-reactor type combinations : %d\n', ...
    height(countryER));

fprintf('Valid annual ER observations      : %d\n', ...
    height(T));

fprintf('Annual records flagged            : %d\n', ...
    height(flaggedER));

fprintf('Potential org/inorg reversals     : %d\n', ...
    sum(flaggedER.PossibleSwap));

%% Display potentially reversed organic/inorganic emissions

disp(flaggedER(flaggedER.PossibleSwap, ...
    {'Country','Reactor','Year','ER', ...
    'ReferenceER','FlippedER','FlipImprovement'}));

%% Save country-specific ER statistics

save(fullfile(processedDir, 'local_ER_patched.mat'), ...
    'countryER', 'flaggedER');