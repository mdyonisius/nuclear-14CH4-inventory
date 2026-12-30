%% Description
% Plot global gridded nuclear 14CH4 emissions directly
% from the generated NetCDF inventory.
%
% Methodology:
%   Integrate emission rates over the selected calendar year.
%   Display annual activity using the Mollweide equal-area
%   projection and solid-colored grid cell polygons.
%
% Input:
%   output/netcdf/nuclear_14CH4_2010_2025_*.nc
%
% Output:
%   figures/gridded_emissions_2023_mollweide.fig
%   figures/gridded_emissions_2023_mollweide.png
%
% Units:
%   Input  : Bq/s per grid cell
%   Output : GBq per grid cell per year
%
% Assumptions and limitations:
%   Zero-emission cells are left uncolored.
%   No spatial interpolation or smoothing is applied.
%   Projected grid cells are approximated by quadrilaterals.
%   Projection uses a spherical Earth.
%
% Dependencies:
%   make_netcdf.m
%   MATLAB built-in coastline dataset
%   No Mapping Toolbox required.

clc
clear
close all

%% ========================================================
% USER CONFIGURATION
% =========================================================

plotYear = 2025;

dlat = 1.0;
dlon = 1.0;

temporalResolution = "monthly";

colorScale = "log";       % "log" or "linear"

showGraticule = true;

coastlineColor = [0.35 0.35 0.35];

cmap = turbo(256);

%% ========================================================
% DEFINE DIRECTORIES
% =========================================================

project = currentProject;

netcdfDir = fullfile(project.RootFolder, ...
    'output','netcdf');

figureDir = fullfile(project.RootFolder,'figures');

if ~isfolder(figureDir)
    mkdir(figureDir);
end

filename = fullfile(netcdfDir,sprintf( ...
    'nuclear_14CH4_2010_2025_%gdegLat_%gdegLon_%s.nc', ...
    dlat,dlon,char(temporalResolution)));

assert(isfile(filename),'NetCDF file not found.');

%% ========================================================
% READ NETCDF COORDINATES
% =========================================================

lat = ncread(filename,'lat');
lon = ncread(filename,'lon');

latBounds = ncread(filename,'lat_bnds');
lonBounds = ncread(filename,'lon_bnds');

timeBounds = ncread(filename,'time_bnds');

timestepSeconds = ncread(filename,'timestep_seconds');

nlat = numel(lat);
nlon = numel(lon);

%% ========================================================
% IDENTIFY SELECTED CALENDAR YEAR
% =========================================================

referenceDate = datetime(2010,1,1);

yearStart = days( ...
    datetime(plotYear,1,1)-referenceDate);

yearEnd = days( ...
    datetime(plotYear+1,1,1)-referenceDate);

idx = find(timeBounds(1,:) >= yearStart ...
    & timeBounds(2,:) <= yearEnd);

assert(~isempty(idx),'No timesteps found.');

assert(sum(timestepSeconds(idx)) ...
    == (yearEnd-yearStart)*86400, ...
    'Incomplete calendar-year coverage.');

%% ========================================================
% INTEGRATE ANNUAL EMISSIONS
% =========================================================

annualActivity_GBq = zeros(nlon,nlat);

for t = idx(:)'

    Q = ncread(filename,'emission_rate', ...
        [1 1 t],[nlon nlat 1]);

    annualActivity_GBq = annualActivity_GBq ...
        + double(Q).*timestepSeconds(t)./1e9;

end

%% Global emission total

total_TBq = sum(annualActivity_GBq,'all')/1000;

%% Identify emitting grid cells

[ilon,ilat] = find(annualActivity_GBq > 0);

activity = annualActivity_GBq( ...
    annualActivity_GBq > 0);

nCells = numel(activity);

assert(nCells > 0,'No positive emissions found.');

fprintf('\nGridded emissions for %d:\n\n',plotYear);

fprintf('Timesteps integrated : %d\n',numel(idx));

fprintf('Emitting grid cells  : %d\n',nCells);

fprintf('Global emissions     : %.6f TBq\n',total_TBq);

fprintf('Minimum cell activity: %.4f GBq\n',min(activity));

fprintf('Maximum cell activity: %.4f GBq\n',max(activity));

%% ========================================================
% DEFINE COLOR MAPPING
% =========================================================

% Transform emission activity into explicit RGB colors.
% This avoids interpolated polygon colors and log-scale
% graphics rendering artifacts.

nColors = size(cmap,1);

switch colorScale

    case "log"

        plotValues = log10(activity);

        lowerLimit = floor(min(plotValues));
        upperLimit = ceil(max(plotValues));

        if upperLimit <= lowerLimit
            upperLimit = lowerLimit + 1;
        end

    case "linear"

        plotValues = activity;

        lowerLimit = 0;
        upperLimit = max(activity);

    otherwise

        error('Invalid color scale.');

end

normalizedValues = ...
    (plotValues-lowerLimit) ...
    ./ (upperLimit-lowerLimit);

colorIndex = floor(normalizedValues*nColors)+1;

colorIndex = max(1,min(nColors,colorIndex));

cellColors = cmap(colorIndex,:);

%% ========================================================
% CREATE FIGURE
% =========================================================

fig = figure( ...
    'Color','w', ...
    'Position',[100 100 1400 800], ...
    'Renderer','painters', ...
    'GraphicsSmoothing','off');

ax = axes(fig);

hold(ax,'on');

set(ax, ...
    'Color','w', ...
    'FontSize',12, ...
    'SortMethod','childorder');

view(ax,2);

%% ========================================================
% DRAW GEOGRAPHICAL GRATICULE
% =========================================================

if showGraticule

    gridColor = [0.88 0.88 0.88];

    %% Parallels

    for latitude = -60:30:60

        gridLon = linspace(-180,180,721);

        gridLat = latitude*ones(size(gridLon));

        [x,y] = mollweideProjection(gridLon,gridLat);

        plot(ax,x,y, ...
            'Color',gridColor, ...
            'LineWidth',0.5);

    end

    %% Meridians

    for longitude = -150:30:150

        gridLat = linspace(-90,90,361);

        gridLon = longitude*ones(size(gridLat));

        [x,y] = mollweideProjection(gridLon,gridLat);

        plot(ax,x,y, ...
            'Color',gridColor, ...
            'LineWidth',0.5);

    end

end

%% ========================================================
% DRAW WORLD COASTLINES
% =========================================================

coast = load('coastlines');

coastLon = coast.coastlon(:);
coastLat = coast.coastlat(:);

% Break lines crossing the international date line.

jumps = find(abs(diff(coastLon)) > 180)+1;

coastLon(jumps) = NaN;
coastLat(jumps) = NaN;

[xCoast,yCoast] = mollweideProjection( ...
    coastLon,coastLat);

plot(ax,xCoast,yCoast, ...
    'Color',coastlineColor, ...
    'LineWidth',0.65);

%% ========================================================
% DRAW SOLID EMISSION GRID CELLS
% =========================================================

% Each grid cell consists of four projected vertices.
% Each polygon receives a single explicit RGB color.
% No interpolation, transparency or polygon edges.

for i = 1:nCells

    west = lonBounds(1,ilon(i));
    east = lonBounds(2,ilon(i));

    south = latBounds(1,ilat(i));
    north = latBounds(2,ilat(i));

    cellLon = [west east east west];

    cellLat = [south south north north];

    [x,y] = mollweideProjection(cellLon,cellLat);

    patch(ax, ...
        'XData',x, ...
        'YData',y, ...
        'FaceColor',cellColors(i,:), ...
        'FaceAlpha',1, ...
        'EdgeColor','none', ...
        'FaceLighting','none');

end

%% ========================================================
% DRAW MOLLWEIDE MAP BOUNDARY
% =========================================================

% Draw only the outline, not a filled polygon.

boundaryLat = linspace(-90,90,721);

[xWest,yWest] = mollweideProjection( ...
    -180*ones(size(boundaryLat)),boundaryLat);

[xEast,yEast] = mollweideProjection( ...
    180*ones(size(boundaryLat)),boundaryLat);

plot(ax,xWest,yWest, ...
    'Color',[0.3 0.3 0.3], ...
    'LineWidth',0.8);

plot(ax,xEast,yEast, ...
    'Color',[0.3 0.3 0.3], ...
    'LineWidth',0.8);

%% ========================================================
% FORMAT COLORBAR
% =========================================================

colormap(ax,cmap);

% Use a linear graphics color scale even when the data
% have been transformed logarithmically.

set(ax,'ColorScale','linear');

clim(ax,[lowerLimit upperLimit]);

cb = colorbar(ax,'southoutside');

cb.FontSize = 12;
cb.TickDirection = 'out';

switch colorScale

    case "log"

        cb.Ticks = lowerLimit:upperLimit;

        cb.TickLabels = arrayfun( ...
            @(v) sprintf('10^{%d}',v), ...
            cb.Ticks, ...
            'UniformOutput',false);

        cb.TickLabelInterpreter = 'tex';

end

cb.Label.String = ...
    '^{14}CH_4 emissions (GBq cell^{-1} yr^{-1})';

cb.Label.FontSize = 13;

%% ========================================================
% FORMAT WORLD MAP
% =========================================================

axis(ax,'equal');

xlim(ax,[-2*sqrt(2),2*sqrt(2)]*1.02);

ylim(ax,[-sqrt(2),sqrt(2)]*1.02);

set(ax, ...
    'XLimMode','manual', ...
    'YLimMode','manual');

axis(ax,'off');

title(ax,sprintf( ...
    'Global nuclear ^{14}CH_4 emissions, %d', ...
    plotYear), ...
    'FontSize',18, ...
    'FontWeight','bold');

subtitle(ax,sprintf( ...
    'Global total: %.2f TBq yr^{-1} | Grid: %g x %g degrees', ...
    total_TBq,dlat,dlon), ...
    'FontSize',12);

drawnow

%% ========================================================
% SAVE FIGURE
% =========================================================

figureName = fullfile(figureDir, ...
    sprintf('gridded_emissions_%d_mollweide',plotYear));

figFile = char(figureName + ".fig");
pngFile = char(figureName + ".png");

savefig(fig,figFile);

print(fig,pngFile,'-dpng','-r300','-painters');

fprintf('\nFigures saved successfully:\n');
fprintf('%s\n',figFile);
fprintf('%s\n',pngFile);

%% ========================================================
% LOCAL FUNCTION: MOLLWEIDE EQUAL-AREA PROJECTION
% =========================================================

function [x,y] = mollweideProjection(lon,lat)

    lambda = deg2rad(lon);
    phi = deg2rad(lat);

    theta = nan(size(phi));

    valid = isfinite(phi) & isfinite(lambda);

    %% Solve auxiliary latitude equation
    %
    % 2*theta + sin(2*theta) = pi*sin(phi)
    %
    % Bisection is numerically stable near the poles.

    lower = -pi/2*ones(size(phi(valid)));
    upper =  pi/2*ones(size(phi(valid)));

    target = pi*sin(phi(valid));

    for k = 1:50

        mid = (lower+upper)/2;

        residual = 2*mid + sin(2*mid)-target;

        idx = residual < 0;

        lower(idx) = mid(idx);
        upper(~idx) = mid(~idx);

    end

    theta(valid) = (lower+upper)/2;

    %% Handle exact poles

    theta(lat == 90) = pi/2;
    theta(lat == -90) = -pi/2;

    %% Project coordinates

    x = (2*sqrt(2)/pi).*lambda.*cos(theta);

    y = sqrt(2).*sin(theta);

    x(valid & abs(lat) == 90) = 0;

end