%% Description
% see NOTES at the end!
% Import annual reactor-level electricity production from the Laemmel and
% Szidat Zenodo inventory (1954-2025) and digitize operational dates from
% the original Comments column for later daily emission allocation.
%
% Methodology:
%   1. Import the original semicolon-delimited CSV without filtering.
%   2. Preserve reactor names, types, coordinates, annual electricity
%      generation, source data flags and original comments.
%   3. Extract explicitly documented startup, shutdown, suspension and
%      restart dates. The date columns describe events documented on the
%      source row; dates are not propagated to other reactor-year rows.
%   4. Flag malformed dates, unrecognized date comments and inconsistent
%      chronology for manual review. Do not guess missing dates.
%
% Input:
%   data/raw/electricity_production_2025/
%   Nuclear_electricity_supplied_per_reactor_per_year_1954_2025.csv
%
% Output:
%   data/processed/electricity_production.mat
%   electricity : original table plus operational date and review columns.
%   dateReview  : subset of rows requiring manual date review.
%
% Units and data provenance:
%   Electricity_supplied_GWh : GWh per calendar year.
%   Latitude, Longitude     : decimal degrees.
%   DataFlag O/E             : original/estimated electricity data.
%   Operational dates       : MATLAB datetime (NaT = unavailable).
%
% Assumptions and limitations:
%   The source's date terminology is retained; startup is not necessarily
%   first criticality. 'from ... to ...', 'until' and 'stopped' are treated
%   as source-reported shutdown/end dates, distinct from suspension.
%   Dates are not independently verified against IAEA PRIS. A parsed date
%   can still be questionable; consult DateReview before using it.
%   No reactor matching, daily allocation, filtering, or emission
%   estimation is performed. In particular, shutdown dates do not imply
%   that reported gaseous emissions after shutdown are zero.
%
% Dependencies:
%   Active MATLAB project and the original Zenodo electricity CSV file.

clc
clear
close all

%% Define directories

project = currentProject;
rootDir = project.RootFolder;

rawDir = fullfile(rootDir, 'data', 'raw', ...
    'electricity_production_2025');

processedDir = fullfile(rootDir, 'data', 'processed');

filename = ...
    'Nuclear_electricity_supplied_per_reactor_per_year_1954_2025.csv';

filepath = fullfile(rawDir, filename);

assert(isfile(filepath), 'Electricity production CSV not found.');

if ~isfolder(processedDir)
    mkdir(processedDir);
end

%% Import original electricity production data

opts = detectImportOptions(filepath, 'Delimiter', ';');

textVars = {'Country', 'Site', 'ReactorType', ...
    'DataFlag', 'Comments'};

numericVars = {'Latitude', 'Longitude', 'Year', ...
    'Electricity_supplied_GWh'};

opts = setvartype(opts, textVars, 'string');
opts = setvartype(opts, numericVars, 'double');

opts = setvaropts(opts, numericVars, ...
    'TreatAsMissing', {'NA'});

electricity = readtable(filepath, opts);

%% Initialize operational date columns

n = height(electricity);

electricity.StartDate      = NaT(n,1);
electricity.ShutdownDate   = NaT(n,1);
electricity.SuspensionDate = NaT(n,1);
electricity.RestartDate    = NaT(n,1);
electricity.DateReview     = false(n,1);
electricity.DateReviewNote = strings(n,1);

% Match full numeric date tokens, including malformed day lengths.
% Do not accidentally interpret a three-digit day as a two-digit day.

dateToken = '(\d{4}-\d{1,2}-\d+)';

patterns = { ...
    ['(?<![A-Za-z])(?:since|from)\s+' dateToken], ...
    ['(?<![A-Za-z])(?:to|until|stopped)\s+' dateToken], ...
    ['(?<![A-Za-z])suspended\s+' dateToken], ...
    ['(?<![A-Za-z])(?:re-start|end of suspension)\s+' dateToken]};

dateVars = {'StartDate', 'ShutdownDate', ...
    'SuspensionDate', 'RestartDate'};

%% Digitize source-reported operational dates

for i = 1:n

    if ismissing(electricity.Comments(i))
        continue
    end

    comment = char(electricity.Comments(i));
    notes = strings(0,1);

    % Ignore ordinary year ranges in electricity estimation comments.

    allTokens = regexp(comment, dateToken, 'match');

    if isempty(allTokens)
        continue
    end

    nRecognized = 0;

    for j = 1:numel(patterns)

        tokens = regexpi(comment, patterns{j}, 'tokens');
        nRecognized = nRecognized + numel(tokens);

        if isempty(tokens)
            continue
        end

        % Flag multiple dates associated with the same event type.

        if numel(tokens) > 1
            notes(end+1,1) = "Multiple dates for " ...
                + string(dateVars{j});
            continue
        end

        rawDate = tokens{1}{1};

        [parsedDate, valid] = parseSourceDate(rawDate);

        if valid

            electricity.(dateVars{j})(i) = parsedDate;

        else

            notes(end+1,1) = "Invalid " ...
                + string(dateVars{j}) ...
                + ": " + string(rawDate);

        end

    end

    % Flag dates that could not be associated with a recognized event.

    if nRecognized ~= numel(allTokens)
        notes(end+1,1) = "Unrecognized date token in Comments";
    end

    %% Check consistency of operational dates

    % Startup dates can legitimately precede the reporting year because
    % some shutdown-year comments contain the entire operational period.

    startDate = electricity.StartDate(i);
    endDate = electricity.ShutdownDate(i);
    recordYear = electricity.Year(i);

    if ~isnat(startDate) && year(startDate) > recordYear
        notes(end+1,1) = "Startup date later than record year";
    end

    if ~isnat(endDate) && year(endDate) ~= recordYear
        notes(end+1,1) = "Shutdown date differs from record year";
    end

    if ~isnat(startDate) && ~isnat(endDate) ...
            && endDate < startDate

        notes(end+1,1) = "Shutdown date precedes startup date";

    end

    % Check suspension and restart dates against the reporting year.

    for j = 3:4

        eventDate = electricity.(dateVars{j})(i);

        if ~isnat(eventDate) && year(eventDate) ~= recordYear

            notes(end+1,1) = string(dateVars{j}) ...
                + " differs from record year";

        end

    end

    % Preserve identified issues for subsequent manual review.

    if ~isempty(notes)

        electricity.DateReview(i) = true;
        electricity.DateReviewNote(i) = strjoin(notes, "; ");

    end

end

%% Standardize date display format

for j = 1:numel(dateVars)

    electricity.(dateVars{j}).Format = 'yyyy-MM-dd';

end

%% Basic bookkeeping

reactors = unique(electricity(:, {'Country','Site'}));

fprintf('Total records imported: %d\n', height(electricity));

fprintf('Unique reactor identifiers: %d\n', height(reactors));

fprintf('Temporal coverage: %d-%d\n', ...
    min(electricity.Year), max(electricity.Year));

fprintf('Original records: %d\n', ...
    sum(electricity.DataFlag == "O"));

fprintf('Estimated records: %d\n', ...
    sum(electricity.DataFlag == "E"));

fprintf('Missing electricity values: %d\n', ...
    sum(isnan(electricity.Electricity_supplied_GWh)));

%% Operational date bookkeeping

fprintf('\nParsed operational date records:\n');

for j = 1:numel(dateVars)

    fprintf('%-16s: %d\n', dateVars{j}, ...
        sum(~isnat(electricity.(dateVars{j}))));

end

%% Identify records requiring manual date review

dateReview = electricity(electricity.DateReview,:);

fprintf('\nRecords requiring date review: %d\n', ...
    height(dateReview));

if ~isempty(dateReview)

    disp(dateReview(:, {'Country', 'Site', 'Year', ...
        'Comments', 'DateReviewNote'}));

end

%% Save processed electricity data

save(fullfile(processedDir, 'electricity_production.mat'), ...
    'electricity', 'dateReview');

%% Local function: strict date conversion

function [d, valid] = parseSourceDate(rawDate)
% Convert an ISO date without silently normalizing malformed values.
% Return NaT if the string is not an exact, valid yyyy-MM-dd date.

    d = NaT;
    valid = false;

    if isempty(regexp(rawDate, ...
            '^\d{4}-\d{2}-\d{2}$', 'once'))

        return

    end

    try

        candidate = datetime(rawDate, ...
            'InputFormat', 'yyyy-MM-dd', ...
            'Format', 'yyyy-MM-dd');

        if ~isnat(candidate) && strcmp(char(candidate), rawDate)

            d = candidate;
            valid = true;

        end

    catch

        % Invalid date: leave as NaT and flag the original source row.

    end

end

%% Operational date quality control report
% The electricity production inventory contains 21,448 records spanning
% 1954-2025. Automatic extraction of operational dates from the original
% Comments column yielded the following results:
%
%   Startup dates    : 548
%   Shutdown dates   : 181
%   Suspension dates : 36
%   Restart dates    : 12
%
% Eight records were flagged for manual date review, five of which are
% associated with our target reactor types (PWR, BWR, VVER, and HWGCR).
%
% Findings for relevant reactor types:
%
%   1. Tianwan-1 (China, VVER)
%      Original startup date : 2006-05-122
%      Corrected startup date: 2006-05-12
%      Issue: Seems like typo error in the day.
%
%   2. Yangjiang-3 (China, PWR)
%      Original startup date : 2025-10-18
%      Corrected startup date: 2015-10-18
%      Issue: Seems like typo error in the year.
%
%   3. Lingen (Germany, BWR)
%      Reported startup date : 1968-07-01
%      Reported shutdown date: 1977-01-05
%      Issue: Shutdown date differs from the record year (1979).
%      Both operational dates are correct. The electricity inventory
%      contains zero electricity production records through 1979.
%      No date correction is required.
%
%   4. Shimane-2 (Japan, BWR)
%      Original startup date : 1998-07-11
%      Corrected startup date: 1988-07-11
%      Issue: Seems like typo error in the year.
%
%   5. Dresden-1 (USA, BWR)
%      Original startup date : 1978-10-31
%      Original shutdown date: 1960-04-15
%      Corrected startup date : 1960-04-15
%      Corrected shutdown date: 1978-10-31
%      Issue: Startup and shutdown dates were reversed.
%
% The remaining three flagged records (Bruce-2, Bilibino-1, and
% Hunterston B-2) are outside our target reactor classifications
% and were not investigated further.
%
% Corrected operational dates were checked against publicly available
% reactor metadata from the World Nuclear Association.
%
% Implications for the emission inventory:
%   Of the five relevant flagged records, only Yangjiang-3 requires a
%   date correction that directly affects the temporal allocation of
%   electricity-based emissions within our 2010-2025 study period.
%
%   Shutdown dates differing from the electricity record year are not
%   necessarily erroneous, since electricity production may cease before
%   the official permanent shutdown date.
%
%   Permanent shutdown dates should constrain electricity-based emission
%   estimates but should not be used to exclude reported gaseous 14C
%   emissions associated with post-shutdown or decommissioning activities.
%
% Treatment:
%   No automatic corrections are applied during data import. Original
%   source comments and date review flags are preserved for provenance.
%   Date corrections will be implemented separately during construction
%   of the master reactor metadata table.