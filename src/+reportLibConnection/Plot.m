classdef (Abstract) Plot

    methods (Static = true)
        %-----------------------------------------------------------------%
        function imgFileName = Controller(reportInfo, analyzedData, imgSettings)
            arguments
                reportInfo
                analyzedData
                imgSettings
            end

            generalSettings = reportInfo.Settings;
            measTable       = analyzedData.InfoSet.measTable;
            refPointsTable  = analyzedData.InfoSet.stationTable;

            % Container
            hFigure    = reportInfo.App.UIFigure;
            hContainer = findobj(hFigure, 'Tag', 'reportGeneratorContainer');
            if isempty(hContainer)
                hContainer = reportLibConnection.Plot.ContainerCreation(hFigure);
            end

            if ~isempty(hContainer.Children)
                delete(hContainer.Children)
            end

            % Cria eixos de acordo com estabelecido no JSON.
            tiledPos     = 1;
            tiledSpan    = str2double(strsplit(imgSettings.Layout, ':'));

            axesParent   = tiledlayout(hContainer, sum(tiledSpan), 1, "Padding", "tight", "TileSpacing", "tight");           
            [axesType,   ...
             axesXLabel, ...
             axesYLabel, ...
             axesYScale] = plot.axes.TypeMapping({imgSettings.Name});

            for ii = 1:numel(axesType)
                xLabelFlag  = true;
                
                switch axesType{ii}
                    case 'Geographic'
                        hAxes = plot.axes.Creation(axesParent, 'Geographic',  {'Basemap',  generalSettings.reportLib.basemap, ...
                                                                               'Color',    [.2, .2, .2], 'GridColor', [.5, .5, .5]});

                        if ismember(generalSettings.plot.geographicAxes.basemap, {'darkwater', 'none'})
                            hAxes.Grid = 'on';
                        end
                    
                        set(hAxes.LatitudeAxis,  'TickLabels', {}, 'Color', 'none')
                        set(hAxes.LongitudeAxis, 'TickLabels', {}, 'Color', 'none')
                        
                        geolimits(hAxes, 'auto')
                    
                        plot.axes.Colormap(hAxes, generalSettings.plot.geographicAxes.colormap)
                        plot.axes.Colorbar(hAxes, generalSettings.plot.geographicAxes.colorbar)

                        legend(hAxes, 'Location', 'southwest', 'Color', [.94,.94,.94], 'EdgeColor', [.9,.9,.9], 'NumColumns', 4, 'LineWidth', .5, 'FontSize', 7.5, 'PickableParts', 'none')

                    case 'Cartesian'
                        hAxes = plot.axes.Creation(axesParent, 'Cartesian', {'XColor', [.15,.15,.15], 'YColor', [.15,.15,.15]});
                        if (numel(imgSettings) > 1) && (ii < numel(imgSettings)) && any(strcmp(axesType(ii+1:end), 'Cartesian'))
                            xLabelFlag = false;
                        end
                end
                hAxes.Layout.Tile     = tiledPos;
                hAxes.Layout.TileSpan = [tiledSpan(ii) 1];
            
                % PLOT
                plotNames = strsplit(imgSettings(ii).Name, '+');
                for plotTag = plotNames
                    switch plotTag{1}
                        case 'DriveTest'
                            plot.draw.Measures(hAxes, measTable, generalSettings.context.MONITORINGPLAN.electricFieldStrengthThreshold, generalSettings);
                            geolimits(hAxes, hAxes.LatitudeLimits, hAxes.LongitudeLimits)
                            plot.draw.Points(hAxes, refPointsTable, 'Estações de referência PM-RNI', generalSettings)

                        case 'ManualMeasurement'
                            [manualStationTable, manualMeasTable] = reportLibConnection.Plot.ManualMeasurementData(reportInfo, analyzedData);
                            if isempty(manualMeasTable)
                                imgFileName = '';
                                return
                            end

                            limits = plot.draw.StationsWithMeasures(hAxes, manualStationTable, manualMeasTable, analyzedData.InfoSet.distanceTHR, analyzedData.InfoSet.threshold, generalSettings);
                            if ~isempty(limits)
                                geolimits(hAxes, limits{1}, limits{2})
                            end

                        case 'ChannelPower'
                            % ...                          
    
                        case 'Route'
                            % ...
                    end
                end
                
                % POST-PLOT
                switch axesType{ii}
                    case 'Geographic'
                        % Força renderização do basemap usando função waitfor
                        % customizada, evitando, assim, o risco de parar a
                        % execução (no caso de uso da MATLAB built-in waitfor).

                        % Protegido por bloco try/catch porque o basemap não 
                        % é informação essencial do plot e esse approach de usar 
                        % o objeto "TileReader" é algo não documentado, sujeito 
                        % a alterações pela Mathworks.
                        try
                            tilesController = struct(hAxes).BasemapManager.TileReader;
                            if ~tilesController.MapTileAcquired && tilesController.NumMapTilesInCache == 0
                                % waitfor(tilesController, 'NumMapTilesInCache')
                                matlab.waitfor(tilesController, 'NumMapTilesInCache', @(x) x~=0, .100, 10)
                            end
                        catch
                        end

                    case 'Cartesian'
                        % ...
                end
                tiledPos = tiledPos+tiledSpan(ii);
            end
            drawnow

            % Espera renderizar e salva a imagem...
            defaultFilename = appEngine.util.DefaultFileName(generalSettings.fileFolder.tempPath, class.Constants.appName, reportInfo.Function.var_Issue);
            imgFileName     = sprintf('%s.%s', defaultFilename, generalSettings.reportLib.image.format);
            if ~ismember(reportInfo.Model.Version, {'final', 'Definitiva'})
                imgFileName = replace(imgFileName, 'Image', '~Image');
            end
            
            exportgraphics(hContainer, imgFileName, 'ContentType', 'image', 'Resolution', generalSettings.reportLib.image.resolutionDpi, 'BackgroundColor', [1,1,1])
            
            while true
                pause(1)
                if isfile(imgFileName)
                    break
                end
            end

            delete(hContainer.Children)
        end

        %-----------------------------------------------------------------%
        function [stationTable, measTable] = ManualMeasurementData(reportInfo, analyzedData)
            % "stationTable": locais com medidas manuais (colunas "Station", 
            % "Latitude" e "Longitude"; "Station" ≤ 0 para ponto crítico). 
            % "measTable": as medidas ("Latitude", "Longitude" e "FieldValue").
            manualTable  = reportLibConnection.Table.ManualMeasurementByLocation(reportInfo, analyzedData);

            [~, firstIdxs] = unique(manualTable.ID, 'stable');
            stationTable = table( ...
                double(manualTable.Station(firstIdxs)), nan(numel(firstIdxs), 1), nan(numel(firstIdxs), 1), ...
                'VariableNames', {'Station', 'Latitude', 'Longitude'} ...
            );

            switch reportInfo.Context
                case 'MONITORINGPLAN'
                    refTable = analyzedData.InfoSet.stationTable;

                    for ii = 1:height(stationTable)
                        refIdx = find(double(refTable.("Estação")) == stationTable.Station(ii), 1);
                        if ~isempty(refIdx)
                            stationTable.Latitude(ii)  = refTable.("Latitude")(refIdx);
                            stationTable.Longitude(ii) = refTable.("Longitude")(refIdx);
                        end
                    end

                case 'EXTERNALREQUEST'
                    refTable = analyzedData.InfoSet.pointsTable;
                    refIDs   = reportLibConnection.Table.manualMeasurementIDs(refTable, "Station", "Latitude", "Longitude");

                    [isFound, refIdxs] = ismember(manualTable.ID(firstIdxs), refIDs);
                    stationTable.Latitude(isFound)  = refTable.Latitude(refIdxs(isFound));
                    stationTable.Longitude(isFound) = refTable.Longitude(refIdxs(isFound));
            end

            measTable = table( ...
                manualTable.Latitude, manualTable.Longitude, manualTable.FieldValue, ...
                'VariableNames', {'Latitude', 'Longitude', 'FieldValue'} ...
            );
        end

        %-----------------------------------------------------------------%
        function hContainer = ContainerCreation(hFigure)
            xWidth     = class.Constants.windowSize(1);
            yHeight    = class.Constants.windowSize(2);    
            hContainer = uipanel(hFigure, AutoResizeChildren='off',          ...
                                          Position=[100 100 xWidth yHeight], ...
                                          BorderType='none',                 ...
                                          BackgroundColor=[0 0 0],           ...
                                          Visible=0,                         ...
                                          Tag="reportGeneratorContainer");
        end
    end

end