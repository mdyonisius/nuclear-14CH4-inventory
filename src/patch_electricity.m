%% Description
% Apply verified corrections to operational dates in the nuclear
% electricity production inventory imported from Laemmel and Szidat.
%
% During the initial import, eight records were flagged for manual
% date review. Five of these records correspond to reactor types
% relevant to the nuclear 14CH4 emission inventory (PWR, BWR, VVER,
% and HWGCR).
%
% Four records contain confirmed transcription errors:
%
%   Tianwan-1 (China, VVER):
%       Startup: 2006-05-122 -> 2006-05-12
%
%   Yangjiang-3 (China, PWR):
%       Startup: 2025-10-18 -> 2015-10-18
%
%   Shimane-2 (Japan, BWR):
%       Startup: 1998-07-11 -> 1988-07-11
%
%   Dresden-1 (USA, BWR):
%       Startup: 1978-10-31 -> 1960-04-15
%       Shutdown: 1960-04-15 -> 1978-10-31
%
% The corrected dates were checked against reactor metadata from
% IAEA PRIS - SEE SCREENSHOTS in folder
%
% Lingen (Germany, BWR) is not corrected because the original
% operational dates are valid despite the shutdown date differing
% from the electricity record year.
%
% The remaining flagged records (Bruce-2, Bilibino-1, and
% Hunterston B-2) are outside our target reactor classifications
% and are left unchanged.
%
% Methodology:
%   Identify affected records using exact matches of country,
%   reactor name, and reporting year. Apply explicit corrections
%   to the digitized datetime variables without modifying the
%   original source comments or electricity production values.
%
%   Preserve the original date review information and introduce
%   additional columns documenting manually corrected records.
%
% Input:
%   data/processed/electricity_production.mat
%
% Output:
%   data/processed/electricity_production_patched.mat
%
%   electricity       : Patched electricity production table.
%   dateReview        : Remaining flagged records.
%   dateReviewOriginal: Original flagged records before patching.
%   patchLog          : Records with manually corrected dates.
%
% Limitations:
%   Only explicitly identified and verified errors are corrected.
%   No missing dates are estimated. No operational dates are
%   propagated across reactor-year records.
%   No electricity production values are modified.
%   The original imported MAT file remains unchanged.
%
% Dependencies:
%   import_electricity.m must be executed before running this script.

clc
clear
close all

%% Load original processed electricity production data

project = currentProject;
rootDir = project.RootFolder;

processedDir = fullfile(rootDir, 'data', 'processed');

load(fullfile(processedDir, 'electricity_production.mat'));

%% Preserve original date review information

dateReviewOriginal = dateReview;

%% Initialize patch bookkeeping columns

electricity.DatePatched = false(height(electricity),1);
electricity.DatePatchNote = strings(height(electricity),1);

%% Patch 1: Tianwan-1, China

idx = electricity.Country == "China" ...
    & electricity.Site == "Tianwan-1" ...
    & electricity.Year == 2006;

assert(sum(idx) == 1, 'Tianwan-1 match is not unique.');

electricity.StartDate(idx) = datetime(2006,5,12);

electricity.DatePatched(idx) = true;
electricity.DatePatchNote(idx) = ...
    "Startup corrected: 2006-05-122 to 2006-05-12";

%% Patch 2: Yangjiang-3, China

idx = electricity.Country == "China" ...
    & electricity.Site == "Yangjiang-3" ...
    & electricity.Year == 2015;

assert(sum(idx) == 1, 'Yangjiang-3 match is not unique.');

electricity.StartDate(idx) = datetime(2015,10,18);

electricity.DatePatched(idx) = true;
electricity.DatePatchNote(idx) = ...
    "Startup corrected: 2025-10-18 to 2015-10-18";

%% Patch 3: Shimane-2, Japan

idx = electricity.Country == "Japan" ...
    & electricity.Site == "Shimane-2" ...
    & electricity.Year == 1988;

assert(sum(idx) == 1, 'Shimane-2 match is not unique.');

electricity.StartDate(idx) = datetime(1988,7,11);

electricity.DatePatched(idx) = true;
electricity.DatePatchNote(idx) = ...
    "Startup corrected: 1998-07-11 to 1988-07-11";

%% Patch 4: Dresden-1, USA

idx = electricity.Country == "USA" ...
    & electricity.Site == "Dresden-1" ...
    & electricity.Year == 1978;

assert(sum(idx) == 1, 'Dresden-1 match is not unique.');

electricity.StartDate(idx) = datetime(1960,4,15);
electricity.ShutdownDate(idx) = datetime(1978,10,31);

electricity.DatePatched(idx) = true;
electricity.DatePatchNote(idx) = ...
    "Original startup and shutdown dates reversed";

%% Update date review flags

% Remove the active review flag for corrected records.
% Original review notes are retained for provenance.

electricity.DateReview(electricity.DatePatched) = false;

%% Generate patch log

patchLog = electricity(electricity.DatePatched,:);

disp(patchLog(:, {'Country','Site','ReactorType','Year', ...
    'StartDate','ShutdownDate','DatePatchNote'}));

%% Identify remaining flagged records

dateReview = electricity(electricity.DateReview,:);

%% Summarize patch results

fprintf('\nOperational date patch summary:\n');
fprintf('Total electricity records    : %d\n', height(electricity));
fprintf('Original flagged records     : %d\n', height(dateReviewOriginal));
fprintf('Manually patched records     : %d\n', height(patchLog));
fprintf('Remaining flagged records    : %d\n', height(dateReview));

%% Save patched electricity production data

save(fullfile(processedDir, ...
    'electricity_production_patched.mat'), ...
    'electricity', 'dateReview', 'dateReviewOriginal', 'patchLog');

fprintf('\nPatched electricity production data saved.\n');