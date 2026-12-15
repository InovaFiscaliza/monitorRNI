classdef (Abstract) draw

    methods (Static = true)
        %-----------------------------------------------------------------%
        function Measures(hAxes, measurementTable, fieldReferenceValue, generalSettings)
            if ~isempty(measurementTable)
                hMeasures = geoscatter(hAxes, measurementTable.Latitude, measurementTable.Longitude, [], measurementTable.FieldValue, ...
                    'filled', 'DisplayName', 'Medidas', 'Tag', 'Measures');
                plot.datatip.Template(hMeasures, "Coordinates+Level")

                riskIdxs = find(measurementTable.FieldValue > fieldReferenceValue);
                if ~isempty(riskIdxs)
                    riskLatitudes  = measurementTable.Latitude(riskIdxs);
                    riskLongitudes = measurementTable.Longitude(riskIdxs);
    
                    geoscatter(hAxes, riskLatitudes, riskLongitudes, ...
                        'Marker', '^', 'MarkerFaceColor', generalSettings.plot.riskMeasures.color, ...
                        'MarkerEdgeColor', generalSettings.plot.riskMeasures.color, ...
                        'SizeData', generalSettings.plot.riskMeasures.size, ...
                        'PickableParts', 'none', 'DisplayName', sprintf('> %.0f V/m', fieldReferenceValue), 'Tag', 'RiskMeasures' ...
                    );
                end
            end
        end

        %-----------------------------------------------------------------%
        function limits = StationsWithMeasures(hAxes, stationTable, measurementTable, distanceKm, fieldReferenceValue, generalSettings)
            % Plota um conjunto de estações e as suas medidas. Cada estação 
            % (marcador e círculo no entorno) possui cor própria, de forma a ser 
            % distinguida no mapa e na legenda.
            %
            % • stationTable: tabela com as colunas "Station" (≤ 0 para ponto crítico), 
            %   "Latitude" e "Longitude" (locais com coordenadas NaN são omitidos).
            % • measurementTable: tabela com as colunas "Latitude", "Longitude" e "FieldValue".
            % • limits: {latitudeLimits, longitudeLimits} que abrangem estações 
            %   (com o raio do círculo) e medidas, a critério do chamador aplicar
            %   (geolimits). Vazio se não houver o que plotar.
            radiusDeg   = km2deg(distanceKm);
            numStations = height(stationTable);

            if numStations <= 7
                stationColors = lines(numStations);
            else
                stationColors = hsv(numStations);
            end

            hasCoordinates = ~isnan(stationTable.Latitude) & ~isnan(stationTable.Longitude);
            for stationIdx = find(hasCoordinates)'
                stationLatitude  = stationTable.Latitude(stationIdx);
                stationLongitude = stationTable.Longitude(stationIdx);

                drawcircle(hAxes, ...
                    'Position', [stationLatitude, stationLongitude], 'Radius', radiusDeg, ...
                    'Color', stationColors(stationIdx,:), 'FaceAlpha', generalSettings.plot.circleRegion.faceAlpha, ...
                    'EdgeAlpha', generalSettings.plot.circleRegion.edgeAlpha, ...
                    'FaceSelectable', 0, 'InteractionsAllowed', 'none', 'Tag', 'Station' ...
                );

                if stationTable.Station(stationIdx) > 0
                    displayName = sprintf('Estação nº %d', stationTable.Station(stationIdx));
                else
                    displayName = sprintf('Ponto Crítico (%.6f, %.6f)', stationLatitude, stationLongitude);
                end

                hStation = geoscatter(hAxes, stationLatitude, stationLongitude, 300, ...
                    'Marker', '^', 'MarkerFaceColor', stationColors(stationIdx,:), ...
                    'MarkerEdgeColor', stationColors(stationIdx,:), ...
                    'SizeData', generalSettings.plot.selectedStation.size, ...
                    'DisplayName', displayName, 'Tag', 'Station' ...
                );
                plot.datatip.Template(hStation, 'Coordinates')
            end

            plot.draw.Measures(hAxes, measurementTable, fieldReferenceValue, generalSettings)

            allLatitudes  = [stationTable.Latitude(hasCoordinates)  - radiusDeg; stationTable.Latitude(hasCoordinates)  + radiusDeg; measurementTable.Latitude];
            allLongitudes = [stationTable.Longitude(hasCoordinates) - radiusDeg; stationTable.Longitude(hasCoordinates) + radiusDeg; measurementTable.Longitude];

            limits = {};
            if ~isempty(allLatitudes)
                latitudePadding  = max(0.1 * (max(allLatitudes)  - min(allLatitudes)),  km2deg(0.05));
                longitudePadding = max(0.1 * (max(allLongitudes) - min(allLongitudes)), km2deg(0.05));
                limits = {[max(min(allLatitudes)  - latitudePadding,  -90),  min(max(allLatitudes)  + latitudePadding,  90)], ...
                          [max(min(allLongitudes) - longitudePadding, -180), min(max(allLongitudes) + longitudePadding, 180)]};
            end
        end

        %-----------------------------------------------------------------%
        function Points(hAxes, referencePointsTable, displayName, generalSettings)
            if ~isempty(referencePointsTable)
                pointLatitudes  = referencePointsTable.Latitude;
                pointLongitudes = referencePointsTable.Longitude;

                hPoints = geoscatter(hAxes, pointLatitudes, pointLongitudes, ...
                    'Marker', '^', 'MarkerFaceColor', generalSettings.plot.stations.color, ...
                    'MarkerEdgeColor', generalSettings.plot.stations.color, ...
                    'SizeData', generalSettings.plot.stations.size, 'DisplayName', displayName, 'Tag', 'Points' ...
                );
                plot.datatip.Template(hPoints, "Coordinates")
            end
        end

        %-----------------------------------------------------------------%
        function SelectedPoint(hAxes, selectedPointTable, generalSettings, callingAppClass)
            arguments
                hAxes
                selectedPointTable
                generalSettings
                callingAppClass {mustBeMember(callingAppClass, {'auxApp.winMonitoringPlan', 'auxApp.winMonitoringPlan_exported', 'auxApp.winExternalRequest', 'auxApp.winExternalRequest_exported'})}
            end


            % (a) Ponto selecionado
            pointLatitude   = selectedPointTable.Latitude;
            pointLongitude  = selectedPointTable.Longitude;

            switch callingAppClass
                case {'auxApp.winMonitoringPlan',  'auxApp.winMonitoringPlan_exported'}
                    distanceKm      = generalSettings.context.MONITORINGPLAN.maxMeasurementDistanceKm;
                    pointLabel      = sprintf('Estação nº %d', selectedPointTable.("Estação"));
                    peakDisplayName = 'Maior nível em torno da estação';

                case {'auxApp.winExternalRequest', 'auxApp.winExternalRequest_exported'}
                    distanceKm      = generalSettings.context.EXTERNALREQUEST.maxMeasurementDistanceKm;
                    pointLabel      = selectedPointTable.ID{1};
                    peakDisplayName = 'Maior nível em torno do ponto';
            end

            hSelectedPoint = geoscatter(hAxes, pointLatitude, pointLongitude, ...
                'Marker', '^', 'MarkerFaceColor', generalSettings.plot.selectedStation.color, ...
                'MarkerEdgeColor', generalSettings.plot.selectedStation.color, ...
                'SizeData', generalSettings.plot.selectedStation.size, ...
                'DisplayName', pointLabel, 'Tag', 'SelectedPoint' ...
            );
            plot.datatip.Template(hSelectedPoint, "Coordinates")

            % (b) Círculo entorno do ponto
            drawcircle(hAxes, ...
                'Position', [pointLatitude, pointLongitude], 'Radius', km2deg(distanceKm), ...
                'Color', generalSettings.plot.circleRegion.color, ...
                'FaceAlpha', generalSettings.plot.circleRegion.faceAlpha, ...
                'EdgeAlpha', generalSettings.plot.circleRegion.edgeAlpha, ...
                'FaceSelectable',  0, 'InteractionsAllowed', 'none', 'Tag', 'SelectedPoint' ...
            );

            % (c) Maior nível em torno do ponto
            maxFieldValue = selectedPointTable.maxFieldValue;
            if maxFieldValue > 0
                maxFieldLatitude   = selectedPointTable.maxFieldLatitude;
                maxFieldLongitude  = selectedPointTable.maxFieldLongitude;

                geoscatter(hAxes, maxFieldLatitude, maxFieldLongitude, maxFieldValue, ...
                    'Marker', 'square', 'MarkerFaceColor', generalSettings.plot.fieldPeak.color, ...
                    'SizeData', generalSettings.plot.fieldPeak.size, ...
                    'DisplayName', peakDisplayName, 'PickableParts', 'none', 'Tag', 'SelectedPoint' ...
                );
            end

            % Zoom automático em torno do ponto
            if generalSettings.plot.selectedStation.automaticZoom
                zoomDistanceKm = generalSettings.plot.selectedStation.automaticZoomFactor * distanceKm;
                plot.zoom(hAxes, pointLatitude, pointLongitude, zoomDistanceKm)
            end
        end
    end
end

