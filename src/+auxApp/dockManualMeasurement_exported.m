classdef dockManualMeasurement_exported < matlab.apps.AppBase

    % Properties that correspond to app components
    properties (Access = public)
        UIFigure                  matlab.ui.Figure
        GridLayout                matlab.ui.container.GridLayout
        AxesContainer             matlab.ui.container.Panel
        AddedMeas                 matlab.ui.container.Tree
        ExportButton              matlab.ui.control.Image
        ImportButton              matlab.ui.control.Image
        AddedMeasLabel            matlab.ui.control.Label
        AddMeasButton             matlab.ui.control.Image
        AddMeasButtonLabel        matlab.ui.control.Label
        MeasPanel                 matlab.ui.container.Panel
        MeasGrid                  matlab.ui.container.GridLayout
        MeasLevel                 matlab.ui.control.NumericEditField
        MeasLevelLabel            matlab.ui.control.Label
        MeasAverageType           matlab.ui.control.DropDown
        MeasAverageTypeLabel      matlab.ui.control.Label
        MeasLongitude             matlab.ui.control.NumericEditField
        MeasLongitudeLabel        matlab.ui.control.Label
        MeasLatitude              matlab.ui.control.NumericEditField
        MeasLatitudeLabel         matlab.ui.control.Label
        MeasTime                  matlab.ui.control.EditField
        MeasTimeLabel             matlab.ui.control.Label
        MeasDate                  matlab.ui.control.DatePicker
        MeasDateLabel             matlab.ui.control.Label
        MeasLabel                 matlab.ui.control.Label
        SensorPanel               matlab.ui.container.Panel
        SensorGrid                matlab.ui.container.GridLayout
        SensorId                  matlab.ui.control.DropDown
        SensorIdLabel             matlab.ui.control.Label
        SensorModel               matlab.ui.control.DropDown
        SensorModelLabel          matlab.ui.control.Label
        SensorUnit                matlab.ui.control.DropDown
        SensorUnitLabel           matlab.ui.control.Label
        SensorLabel               matlab.ui.control.Label
        StationLocationPanel      matlab.ui.container.Panel
        StationLocationGrid       matlab.ui.container.GridLayout
        StationLongitude          matlab.ui.control.NumericEditField
        StationLongitudeLabel     matlab.ui.control.Label
        StationLatitude           matlab.ui.control.NumericEditField
        StationLatitudeLabel      matlab.ui.control.Label
        StationLocationLabelGrid  matlab.ui.container.GridLayout
        CancelEdition             matlab.ui.control.Image
        ConfirmEdition            matlab.ui.control.Image
        Refresh                   matlab.ui.control.Image
        ToggleEditMode            matlab.ui.control.Image
        StationLocationLabel      matlab.ui.control.Label
        NextSelection             matlab.ui.control.Image
        PreviousSelection         matlab.ui.control.Image
        Title                     matlab.ui.control.Label
        TreeContextMenu           matlab.ui.container.ContextMenu
        DeleteNodeMenu            matlab.ui.container.Menu
    end

    
    properties (Access = private)
        %-----------------------------------------------------------------%
        Role = 'secondaryDockApp'
        Context = ''
    end


    properties (Access = public)
        %-----------------------------------------------------------------%
        Container
        isDocked = true
        mainApp
        callingApp
    end


    properties (Access = private)
        %-----------------------------------------------------------------%
        UIAxes
        
        EditingNode = []
        EquipmentTable = table()
        StationInfo = struct('Service', '', 'Municipality', '', 'UF', '')

        StationId = NaN
        StationIdx = []
        StationCoordinates = struct('Latitude', NaN, 'Longitude', NaN)
        IsStationEditing = false
    end
    
    methods (Access = private)
        %-----------------------------------------------------------------%
        function applyJSCustomizations(app)
            appName = class(app);
            elToModify = {
                app.StationLocationPanel;
                app.SensorPanel;
                app.MeasPanel;
                app.Refresh;
                app.ToggleEditMode;
                app.ConfirmEdition;
                app.CancelEdition;
                app.ImportButton;
                app.ExportButton
            };
            ui.CustomizationBase.getElementsDataTag(elToModify);

            try
                sendEventToHTMLSource(app.callingApp.jsBackDoor, 'initializeComponents', { ...
                    struct('appName', appName, 'dataTag', app.StationLocationPanel.UserData.id, 'style', struct('borderRadius', '5px')), ...
                    struct('appName', appName, 'dataTag', app.SensorPanel.UserData.id, 'style', struct('borderRadius', '5px')), ...
                    struct('appName', appName, 'dataTag', app.MeasPanel.UserData.id, 'style', struct('borderRadius', '5px')), ...
                    ...
                    struct('appName', appName, 'dataTag', app.Refresh.UserData.id, 'tooltip', struct('defaultPosition', 'top', 'textContent', 'Restaurar valores iniciais', 'zIndex', 901)), ...
                    struct('appName', appName, 'dataTag', app.ToggleEditMode.UserData.id, 'tooltip', struct('defaultPosition', 'top', 'textContent', 'Ativar ou desativar edição', 'zIndex', 901)), ...
                    struct('appName', appName, 'dataTag', app.ConfirmEdition.UserData.id, 'tooltip', struct('defaultPosition', 'top', 'textContent', 'Confirmar alterações', 'zIndex', 901)), ...
                    struct('appName', appName, 'dataTag', app.CancelEdition.UserData.id, 'tooltip', struct('defaultPosition', 'top', 'textContent', 'Cancelar alterações', 'zIndex', 901)), ...
                    struct('appName', appName, 'dataTag', app.ImportButton.UserData.id, 'tooltip', struct('defaultPosition', 'top', 'textContent', 'Importar medições', 'zIndex', 901)), ...
                    struct('appName', appName, 'dataTag', app.ExportButton.UserData.id, 'tooltip', struct('defaultPosition', 'top', 'textContent', 'Exportar medições em planilha de referência do PM-RNI', 'zIndex', 901)) ...
                });
            catch
            end
        end

        %-----------------------------------------------------------------%
        function initialValues(app, stationIdx)
            set([app.StationLocationPanel, app.SensorPanel, app.MeasPanel], 'BorderColor', [0.8 0.8 0.8])
            
            app.UIAxes = plot.axesCreationController(app.AxesContainer, app.mainApp.General);
            addStyle(app.AddedMeas, uistyle('Interpreter', 'html'))

            limits = [datetime([2024 1 1]), datetime('tomorrow')-seconds(1)];
            app.MeasDate.Limits = limits;

            loadEquipmentTable(app)
            loadSelectedStation(app, stationIdx)

            updateEquipmentItems(app, 'all')
        end

        %-----------------------------------------------------------------%
        function plotStation(app, resetView)
            arguments
                app
                resetView logical = true
            end

            delete(findobj(app.UIAxes.Children, 'Tag', 'Station'))

            generalSettings = app.mainApp.General;
            latitude  = app.StationLatitude.Value;
            longitude = app.StationLongitude.Value;
            DIST_km   = generalSettings.context.MONITORINGPLAN.maxMeasurementDistanceKm;

            % Círculo entorno da estação, igual ao exibido em auxApp.winMonitoringPlan.
            drawcircle(app.UIAxes,                                  ...
                'Position',       [latitude, longitude],            ...
                'Radius',         km2deg(DIST_km),                  ...
                'Color',          generalSettings.plot.circleRegion.color,     ...
                'FaceAlpha',      generalSettings.plot.circleRegion.faceAlpha, ...
                'EdgeAlpha',      generalSettings.plot.circleRegion.edgeAlpha, ...
                'FaceSelectable', 0, 'InteractionsAllowed', 'none', ...
                'Tag',            'Station');

            hPlot = geoscatter(app.UIAxes, latitude, longitude, 300, ...
                'Marker',          '^',                       ...
                'MarkerFaceColor', generalSettings.plot.selectedStation.color, ...
                'MarkerEdgeColor', generalSettings.plot.selectedStation.color, ...
                'SizeData',        generalSettings.plot.selectedStation.size,  ...
                'DisplayName',     sprintf('Estação nº %d', app.StationId), ...
                'Tag',             'Station');
            plot.datatip.Template(hPlot, 'Coordinates')

            if resetView
                % A estação fica no centro do mapa. 
                plot.zoom(app.UIAxes, latitude, longitude, generalSettings.plot.selectedStation.automaticZoomFactor * DIST_km)
            end

           plot.axes.StackingOrder.execute(app.UIAxes, 'ManualMeasurement') 
        end

        %-----------------------------------------------------------------%
        function updateStationROI(app)
            % No modo de edição, o marcador da estação pode ser arrastado no mapa.
            delete(findobj(app.UIAxes.Children, 'Tag', 'StationROI'))

            if ~app.IsStationEditing
                return
            end

            hROI = images.roi.Point(app.UIAxes, ...
                'Position', [app.StationLatitude.Value, app.StationLongitude.Value], ...
                'Color', app.mainApp.General.plot.selectedStation.color, ...
                'MarkerSize', 12, ...
                'Deletable',  false, ...
                'Tag', 'StationROI' ...
            );

            addlistener(hROI, 'MovingROI', @(src, evt)onStationROIEvent(app, src, evt));
            addlistener(hROI, 'ROIMoved',  @(src, evt)onStationROIEvent(app, src, evt));
            addlistener(hROI, 'ObjectBeingDestroyed', @(src, ~)plot.axes.Interactivity.DeleteROIListeners(src));

            plot.axes.StackingOrder.execute(app.UIAxes, 'ManualMeasurement')
        end

        %-----------------------------------------------------------------%
        function onStationROIEvent(app, hROI, event)
            switch event.EventName
                case 'MovingROI'
                    plot.axes.Interactivity.DefaultDisable(app.UIAxes)

                case 'ROIMoved'
                    plot.axes.Interactivity.DefaultEnable(app.UIAxes)

                    app.StationLatitude.Value  = round(min(max(hROI.Position(1), -90),  90),  6);
                    app.StationLongitude.Value = round(min(max(hROI.Position(2), -180), 180), 6);
                    plotStation(app, false)
            end
        end

        %-----------------------------------------------------------------%
        function updateLocationPanelLayout(app, editionStatus)
            arguments
                app
                editionStatus char {mustBeMember(editionStatus, {'on', 'off'})}
            end

            hEditFields = [app.StationLatitude, app.StationLongitude];

            switch editionStatus
                case 'on'
                    app.IsStationEditing = true;
                    app.ToggleEditMode.ImageSource = 'Edit_32Filled.png';
                    set(hEditFields, 'Editable', true)

                    app.StationLocationLabelGrid.ColumnWidth(end-1:end) = {18, 18};
                    app.ConfirmEdition.Enable = 1;
                    app.CancelEdition.Enable  = 1;

                case 'off'
                    app.IsStationEditing = false;
                    app.ToggleEditMode.ImageSource = 'Edit_32.png';
                    set(hEditFields, 'Editable', false)

                    app.StationLocationLabelGrid.ColumnWidth(end-1:end) = {0, 0};
                    app.ConfirmEdition.Enable = 0;
                    app.CancelEdition.Enable  = 0;
            end

            updateStationROI(app)
        end

        %-----------------------------------------------------------------%
        function refreshMeasurementPlot(app)
            plotMeasures(app)
            updateMeasurementSelection(app)
        end

        %-----------------------------------------------------------------%
        function plotMeasures(app)
            delete(findobj(app.UIAxes.Children, 'Tag', 'Measures'))
            delete(findobj(app.UIAxes.Children, 'Tag', 'RiskMeasures'))

            nodes = app.AddedMeas.Children;
            if ~isempty(nodes)
                measurements = [nodes.NodeData];
                measTable    = table([measurements.Latitude]', [measurements.Longitude]', [measurements.FieldValue]', ...
                                     'VariableNames', {'Latitude', 'Longitude', 'FieldValue'});

                % Os círculos são coloridos pelo valor da medida, como em auxApp.winMonitoringPlan.
                plot.draw.Measures(app.UIAxes, measTable, app.mainApp.General.context.MONITORINGPLAN.electricFieldStrengthThreshold, app.mainApp.General);
            end

            plot.axes.StackingOrder.execute(app.UIAxes, 'ManualMeasurement')
        end

        %-----------------------------------------------------------------%
        function updateMeasurementSelection(app)
            % Os nós selecionados na árvore ganham no mapa um ponto destacado 
            % (ROI) que pode ser arrastado.
            delete(findobj(app.UIAxes.Children, 'Tag', 'MeasurementPoint'))

            selectedNodes = app.AddedMeas.SelectedNodes;
            for ii = 1:numel(selectedNodes)
                measurement = selectedNodes(ii).NodeData;

                hROI = images.roi.Point(app.UIAxes, ...
                    'Position',  [measurement.Latitude, measurement.Longitude], ...
                    'Color',     measurementColor(app, measurement.FieldValue), ...
                    'MarkerSize', 12, ...
                    'Deletable', false, ...
                    'Tag', 'MeasurementPoint', ...
                    'UserData',  selectedNodes(ii) ...
                );

                addlistener(hROI, 'MovingROI', @(src, evt)onMeasurementROIEvent(app, src, evt));
                addlistener(hROI, 'ROIMoved',  @(src, evt)onMeasurementROIEvent(app, src, evt));
                addlistener(hROI, 'ObjectBeingDestroyed', @(src, ~)plot.axes.Interactivity.DeleteROIListeners(src));
            end

            plot.axes.StackingOrder.execute(app.UIAxes, 'ManualMeasurement')
        end

        %-----------------------------------------------------------------%
        function rgb = measurementColor(app, fieldValue)
            nodes     = app.AddedMeas.Children;
            allValues = [nodes.NodeData];
            allValues = [allValues.FieldValue];

            try
                cLim = double(app.UIAxes.CLim);
            catch
                cLim = [min(allValues), max(allValues)];
            end

            colorMap = app.UIAxes.Colormap;
            if diff(cLim) <= 0
                normalizedValue = 0.5;
            else
                normalizedValue = min(max((fieldValue - cLim(1)) / diff(cLim), 0), 1);
            end

            rgb = colorMap(1 + round(normalizedValue * (size(colorMap, 1) - 1)), :);
        end

        %-----------------------------------------------------------------%
        function ensureMeasuresVisible(app)
            nodes = app.AddedMeas.Children;
            if isempty(nodes)
                return
            end

            measurements = [nodes.NodeData];
            latitudes    = [measurements.Latitude,  app.StationLatitude.Value];
            longitudes   = [measurements.Longitude, app.StationLongitude.Value];

            if all(latitudes  >= app.UIAxes.LatitudeLimits(1)  & latitudes  <= app.UIAxes.LatitudeLimits(2) & ...
                   longitudes >= app.UIAxes.LongitudeLimits(1) & longitudes <= app.UIAxes.LongitudeLimits(2))
                return
            end

            latPad = max(0.1 * (max(latitudes)  - min(latitudes)),  km2deg(0.05));
            lonPad = max(0.1 * (max(longitudes) - min(longitudes)), km2deg(0.05));
            geolimits(app.UIAxes, [max(min(latitudes)  - latPad, -90),  min(max(latitudes)  + latPad, 90)], ...
                                  [max(min(longitudes) - lonPad, -180), min(max(longitudes) + lonPad, 180)])
        end

        %-----------------------------------------------------------------%
        function onMeasurementROIEvent(app, hROI, event)
            switch event.EventName
                case 'MovingROI'
                    plot.axes.Interactivity.DefaultDisable(app.UIAxes)

                case 'ROIMoved'
                    plot.axes.Interactivity.DefaultEnable(app.UIAxes)

                    node = hROI.UserData;
                    if ~isvalid(node)
                        return
                    end

                    measurement = node.NodeData;
                    measurement.Latitude  = round(min(max(hROI.Position(1), -90),  90),  6);
                    measurement.Longitude = round(min(max(hROI.Position(2), -180), 180), 6);

                    node.NodeData = measurement;
                    node.Text     = measurementNodeText(app, measurement);

                    % Mantém coerente o formulário, caso a medida esteja em edição.
                    if isscalar(app.EditingNode) && isvalid(app.EditingNode) && (app.EditingNode == node)
                        app.MeasLatitude.Value  = measurement.Latitude;
                        app.MeasLongitude.Value = measurement.Longitude;
                    end

                    plotMeasures(app)
                    syncManualMeasurements(app, measurement)
            end
        end

        %-----------------------------------------------------------------%
        function loadStationData(app, stationIdx)
            % Os dados da estação são provenientes da linha selecionada em 
            % auxApp.winMonitoringPlan. O nº da estação é exibido em "StationNumber" 
            % e mantido para registro das medidas.
            stationTable = app.mainApp.projectData.modules.MONITORINGPLAN.stationTable;

            app.StationIdx              = stationIdx;
            app.StationId               = double(stationTable.("Estação")(stationIdx));
            app.StationLatitude.Value        = stationTable.("Latitude")(stationIdx);
            app.StationLongitude.Value       = stationTable.("Longitude")(stationIdx);

            app.StationInfo = struct( ...
                'Service',      char(string(stationTable.("Serviço")(stationIdx))),   ...
                'Municipality', char(string(stationTable.("Município")(stationIdx))), ...
                'UF',           char(string(stationTable.("UF")(stationIdx))));

            app.StationCoordinates = struct('Latitude', app.StationLatitude.Value, 'Longitude', app.StationLongitude.Value);
            updateStationNumber(app)
            updateLocationRefresh(app)
            updateLocationPanelLayout(app, 'off')
        end

        %-----------------------------------------------------------------%
        function updateStationNumber(app)
            app.Title.Text{1} = sprintf('<b>Registro manual de medições em torno da Estação nº %d</b>', app.StationId);
        end

        %-----------------------------------------------------------------%
        function updateLocationRefresh(app)
            % O ícone é exibido apenas quando as coordenadas da estação diferem 
            % das constantes em base ("Lat" e "Long"). Estações importadas de 
            % planilha e ausentes da tabela de referência não possuem registro.
            isEdited = false;

            if ~isempty(app.StationIdx)
                stationTable = app.mainApp.projectData.modules.MONITORINGPLAN.stationTable;
                isEdited = (stationTable.("Lat")(app.StationIdx)  ~= stationTable.("Latitude")(app.StationIdx)) || ...
                           (stationTable.("Long")(app.StationIdx) ~= stationTable.("Longitude")(app.StationIdx));
            end

            app.Refresh.Visible = isEdited;
        end

        %-----------------------------------------------------------------%
        function measurements = projectMeasurements(app)
            % Medidas da estação registradas no projeto 
            % (app.mainApp.projectData.modules.MONITORINGPLAN.manualMeasurement).
            manualTable = app.mainApp.projectData.modules.MONITORINGPLAN.manualMeasurement;
            manualTable = manualTable(manualTable.Station == app.StationId, :);

            measurements = struct('Timestamp', {}, 'Latitude', {}, 'Longitude', {}, 'AverageType', {}, 'FieldValue', {}, 'Sensor', {}, 'SIADS', {});

            for ii = 1:height(manualTable)
                measurements(ii) = struct( ...
                    'Timestamp', manualTable.Timestamp(ii), ...
                    'Latitude', manualTable.Latitude(ii), ...
                    'Longitude', manualTable.Longitude(ii), ...
                    'AverageType', manualTable.AverageType{ii}, ...
                    'FieldValue', manualTable.FieldValue(ii), ...
                    'Sensor', manualTable.Sensor{ii}, ...
                    'SIADS', manualTable.SIADS{ii} ...
                );
            end
        end

        %-----------------------------------------------------------------%
        function loadStationMeasurements(app)
            % Único ponto de criação dos nós de app.AddedMeas: a árvore reflete 
            % as medidas da estação registradas no projeto. Deve ser chamada 
            % após a atualização efetiva do projeto (syncManualMeasurements).
            delete(app.AddedMeas.Children)
            app.EditingNode = [];

            measurements = projectMeasurements(app);
            for ii = 1:numel(measurements)
                uitreenode(app.AddedMeas, 'Text', measurementNodeText(app, measurements(ii)), 'NodeData', measurements(ii), 'ContextMenu', app.TreeContextMenu);
            end
        end

        %-----------------------------------------------------------------%
        function loadSelectedStation(app, stationIdx)
            % A medição em edição é descartada e os campos do sensor e a data 
            % da medição são mantidos, facilitando o registro em estações 
            % sucessivas com o mesmo equipamento.
            app.EditingNode = [];

            loadStationData(app, stationIdx)
            loadStationMeasurements(app)
            plotStation(app)
            refreshMeasurementPlot(app)
            ensureMeasuresVisible(app)
        end

        %-----------------------------------------------------------------%
        function confirmStationEdition(app)
            if isempty(app.StationLatitude.Value) || isempty(app.StationLongitude.Value)
                ui.Dialog(app.UIFigure, 'warning', 'Informe a latitude e a longitude da estação.');
                return
            end

            newCoordinates = struct('Latitude', app.StationLatitude.Value, 'Longitude', app.StationLongitude.Value);
            isEdited       = ~isequal(newCoordinates, app.StationCoordinates);

            app.StationCoordinates = newCoordinates;
            updateStationNumber(app)
            updateLocationPanelLayout(app, 'off')
            plotStation(app, false)

            % A edição é registrada na tabela de estações do projeto, de modo 
            % que persista ao navegar entre estações. Estações importadas de 
            % planilha e ausentes da tabela de referência não possuem registro.
            if isEdited && ~isempty(app.StationIdx)
                ipcMainMatlabCallsHandler(app.mainApp, app, 'onStationCoordinatesEdited', 'MONITORINGPLAN', app.StationIdx, newCoordinates.Latitude, newCoordinates.Longitude)
            end

            updateLocationRefresh(app)
        end

        %-----------------------------------------------------------------%
        function restoreStationCoordinates(app)
            % Retorna aos valores constantes em base ("Lat" e "Long").
            stationTable = app.mainApp.projectData.modules.MONITORINGPLAN.stationTable;

            app.StationLatitude.Value  = stationTable.("Lat")(app.StationIdx);
            app.StationLongitude.Value = stationTable.("Long")(app.StationIdx);
            confirmStationEdition(app)
        end

        %-----------------------------------------------------------------%
        function cancelStationEdition(app)
            app.StationLatitude.Value  = app.StationCoordinates.Latitude;
            app.StationLongitude.Value = app.StationCoordinates.Longitude;

            updateLocationPanelLayout(app, 'off')
            plotStation(app, false)    
        end

        %-----------------------------------------------------------------%
        function loadEquipmentTable(app)
            % A planilha é lida a cada abertura da janela, de forma que 
            % atualizações nela reflitam nas opções dos dropdowns. Utiliza-se a 
            % versão em cache ("ProgramData\...\DataBase"); em caso de erro, a 
            % do próprio projeto ("config\DataBase").
            fileName = 'FISF - Lista de sensores.xlsx';
            [projectFolder, programDataFolder] = appEngine.util.Path(class.Constants.appName, app.mainApp.rootFolder);

            candidates = {fullfile(programDataFolder, 'DataBase', fileName), ...
                          fullfile(projectFolder,     'DataBase', fileName)};

            equipTable = [];
            for ii = 1:numel(candidates)
                try
                    equipTable = readtable(candidates{ii}, 'VariableNamingRule', 'preserve');
                    break
                catch
                end
            end

            if isempty(equipTable)
                error('dockManualMeasurement:EquipmentFileNotFound', 'Não foi possível ler a planilha de equipamentos "%s".', fileName)
            end

            % As colunas de texto são mantidas como cellstr (padrão do MATLAB e 
            % dos itens dos dropdowns). Registros sem identificação ("-" ou 
            % vazio) são descartados.
            requiredColumns = {'Marca', 'Modelo', 'Patrimônio SIADS'};
            requiredValues  = strtrim(equipTable{:, requiredColumns});
            invalidRows     = any(cellfun(@isempty, requiredValues) | strcmp(requiredValues, '-'), 2);
            equipTable(invalidRows, :) = [];

            if isempty(equipTable)
                error('dockManualMeasurement:EquipmentTableEmpty', 'Planilha de equipamentos "%s" não possui registros válidos.', fileName)
            end

            equipTable.MarcaModelo = strcat(strtrim(equipTable.Marca), {' / '}, strtrim(equipTable.Modelo));
            equipTable.SIADSSerial = strcat(strtrim(equipTable.("Patrimônio SIADS")), {' / '}, equipTable.("Nº de Série"));
            app.EquipmentTable = equipTable;
        end

        %-----------------------------------------------------------------%
        function filteredTable = filterEquipmentTable(app, filterUntil)
            % Cada seleção restringe apenas os campos seguintes da ordem 
            % "UG atual" > "Marca / Modelo" > "Patrimônio SIADS / Nº de Série".
            arguments
                app
                filterUntil char {mustBeMember(filterUntil, {'none', 'UG', 'MarcaModelo'})}
            end

            filteredTable = app.EquipmentTable;

            if ismember(filterUntil, {'UG', 'MarcaModelo'}) && ~isempty(app.SensorUnit.Value)
                filteredTable = filteredTable(strcmp(filteredTable.("UG Atual"), app.SensorUnit.Value), :);
            end

            if strcmp(filterUntil, 'MarcaModelo') && ~isempty(app.SensorModel.Value)
                filteredTable = filteredTable(strcmp(filteredTable.MarcaModelo, app.SensorModel.Value), :);
            end
        end

        %-----------------------------------------------------------------%
        function updateEquipmentItems(app, changedField)
            % Os itens dos campos seguintes são restringidos pela seleção, 
            % porém nunca preenchidos: o valor atual é mantido apenas se 
            % ainda for válido; caso contrário, o campo volta a ficar vazio.
            % A exceção é a seleção de "Patrimônio SIADS / Nº de Série" ('SIADS'), 
            % que preenche "Marca / Modelo" quando este estiver vazio.
            arguments
                app
                changedField char {mustBeMember(changedField, {'all', 'UG', 'MarcaModelo', 'SIADS'})}
            end

            emptyItem = {''};

            if ismember(changedField, {'all'})
                app.SensorUnit.Items = [emptyItem, cellstr(unique(app.EquipmentTable.("UG Atual")))'];
            end

            if ismember(changedField, {'all', 'UG'})
                equipTable = filterEquipmentTable(app, 'UG');
                setDropDownItems(app, app.SensorModel, [emptyItem, cellstr(unique(equipTable.MarcaModelo))'])
            end

            if strcmp(changedField, 'SIADS') && isempty(app.SensorModel.Value)
                equipRow = selectedEquipment(app);
                if ~isempty(equipRow)
                    app.SensorModel.Value = char(equipRow.MarcaModelo(1));
                end
            end

            equipTable = filterEquipmentTable(app, 'MarcaModelo');
            setDropDownItems(app, app.SensorId, [emptyItem, cellstr(unique(equipTable.SIADSSerial))'])
        end

        %-----------------------------------------------------------------%
        function setDropDownItems(app, hDropDown, items)
            currentValue = hDropDown.Value;
            hDropDown.Items = items;

            if ismember(currentValue, items)
                hDropDown.Value = currentValue;
            else
                hDropDown.Value = '';
            end
        end

        %-----------------------------------------------------------------%
        function equipRow = selectedEquipment(app)
            % Retorna a linha da planilha de equipamentos correspondente ao 
            % "Patrimônio SIADS / Nº de Série" selecionado (vazio se nenhum).
            equipRow = app.EquipmentTable([], :);

            if isempty(app.SensorId.Value)
                return
            end

            equipTable = filterEquipmentTable(app, 'MarcaModelo');
            equipRow   = equipTable(strcmp(equipTable.SIADSSerial, app.SensorId.Value), :);
            equipRow   = equipRow(1:min(1, height(equipRow)), :);
        end

        %-----------------------------------------------------------------%
        function clearEquipmentFields(app)
            set([app.SensorUnit, app.SensorModel, app.SensorId], 'Items', {''}, 'Value', '')
            updateEquipmentItems(app, 'all')
        end

        %-----------------------------------------------------------------%
        function measurements = nodeMeasurements(app)
            nodes = app.AddedMeas.Children;
            if isempty(nodes)
                measurements = struct([]);
            else
                measurements = [nodes.NodeData];
            end
        end

        %-----------------------------------------------------------------%
        function key = measurementKey(app, measurement)
            key = string(measurement.SIADS);
        end

        %-----------------------------------------------------------------%
        function syncManualMeasurements(app, referenceMeasurements, allMeasurements)
            % Registra em app.mainApp.projectData.modules.MONITORINGPLAN.manualMeasurement 
            % as medidas pertencentes aos conjuntos (estação + sensor, identificado 
            % pelo patrimônio SIADS) das medidas de referência. Conjuntos que ficaram 
            % sem medidas são removidos do projeto. Por padrão, o universo de 
            % medidas é o da árvore; na inclusão e na importação ele é informado 
            % em "allMeasurements", já que a árvore só é atualizada depois 
            % do projeto (loadStationMeasurements).
            if nargin < 3
                allMeasurements = nodeMeasurements(app);
            end
            allKeys = strings(1, numel(allMeasurements));
            for ii = 1:numel(allMeasurements)
                allKeys(ii) = measurementKey(app, allMeasurements(ii));
            end

            refKeys = strings(1, numel(referenceMeasurements));
            for ii = 1:numel(referenceMeasurements)
                refKeys(ii) = measurementKey(app, referenceMeasurements(ii));
            end
            [~, refIdxs] = unique(refKeys, 'stable');

            for ii = refIdxs(:)'
                reference = referenceMeasurements(ii);
                group     = allMeasurements(allKeys == refKeys(ii));

                if isempty(group)
                    ipcMainMatlabCallsHandler(app.mainApp, app, 'onManualMeasurementRemoved', app.StationId, reference.SIADS)
                else
                    ipcMainMatlabCallsHandler(app.mainApp, app, 'onManualMeasurementChanged', buildManualTable(app, group))
                end
            end
        end

        %-----------------------------------------------------------------%
        function setEquipmentFields(app, siads)
            % Preenche os campos do sensor a partir do patrimônio SIADS (usado 
            % na edição de uma medida e na importação). Retorna sem alterações 
            % caso o patrimônio não conste na planilha de equipamentos.
            equipRow = app.EquipmentTable(strcmp(app.EquipmentTable.("Patrimônio SIADS"), char(siads)), :);
            if isempty(equipRow)
                return
            end

            app.SensorUnit.Value = char(equipRow.("UG Atual")(1));
            updateEquipmentItems(app, 'UG')
            app.SensorModel.Value = char(equipRow.MarcaModelo(1));
            updateEquipmentItems(app, 'MarcaModelo')
            app.SensorId.Value = char(equipRow.SIADSSerial(1));
        end

        %-----------------------------------------------------------------%
        function addMeasurement(app)
            invalidFields = {};

            if isnat(app.MeasDate.Value)
                invalidFields{end+1} = 'Data da medição';
            end

            timeOfDay = parseTimeOfDay(app, app.MeasTime.Value);
            if isempty(timeOfDay)
                invalidFields{end+1} = 'Hora da medição';
            end

            requiredFields = {app.MeasLatitude, app.MeasLongitude, app.MeasAverageType, app.MeasLevel};
            requiredLabels = {'Latitude', 'Longitude', 'Tipo de média', 'Nível (V/m)'};
            missingFields  = cellfun(@(x) isempty(x.Value), requiredFields);

            if any(missingFields)
                invalidFields = [invalidFields, requiredLabels(missingFields)];
            end

            if ~isempty(invalidFields)
                ui.Dialog(app.UIFigure, 'warning', sprintf('Preencha os campos obrigatórios: %s.', textFormatGUI.cellstr2FriendlyListWithQuotes(invalidFields)));
                return
            end

            measuredAt = dateshift(app.MeasDate.Value, 'start', 'day') + timeOfDay;
            measuredAt.Format = 'dd/MM/yyyy HH:mm:ss';

            equipRow = selectedEquipment(app);
            if isempty(app.SensorModel.Value) || isempty(equipRow)
                ui.Dialog(app.UIFigure, 'warning', 'Preencha os campos obrigatórios de identificação do sensor: "Marca/Modelo" e "Identificação"');
                return
            end

            measurement = struct( ...
                'Timestamp',    measuredAt, ...
                'Latitude',     app.MeasLatitude.Value,  ...
                'Longitude',    app.MeasLongitude.Value, ...
                'AverageType',  app.MeasAverageType.Value, ...
                'FieldValue',   app.MeasLevel.Value,    ...
                'Sensor',       char(equipRow.MarcaModelo(1)),         ...
                'SIADS',        char(equipRow.("Patrimônio SIADS")(1)) ...
            );

            % Medida idêntica a uma já registrada no projeto (mesmo "Hash") é descartada.
            measurementHash = buildManualTable(app, measurement).Hash{1};
            if ismember(measurementHash, app.mainApp.projectData.modules.MONITORINGPLAN.manualMeasurement.Hash)
                ui.Dialog(app.UIFigure, 'warning', 'A medida informada já foi incluída.');
                return
            end

            % Caso a medida em edição pertença a outro sensor, o conjunto de
            % origem também precisa ser atualizado no projeto.
            allMeasurements       = projectMeasurements(app);
            referenceMeasurements = measurement;

            if isscalar(app.EditingNode) && isvalid(app.EditingNode)
                editedMeasurement = app.EditingNode.NodeData;
                referenceMeasurements(end+1) = editedMeasurement;

                editedIdx = find(arrayfun(@(x) isequal(x, editedMeasurement), allMeasurements), 1);
                allMeasurements(editedIdx) = [];
            end
            allMeasurements = [allMeasurements, measurement];

            syncManualMeasurements(app, referenceMeasurements, allMeasurements)
            loadStationMeasurements(app)

            refreshMeasurementPlot(app)
            ensureMeasuresVisible(app)
        end

        %-----------------------------------------------------------------%
        function editSelectedMeasurement(app)
            selectedNodes = app.AddedMeas.SelectedNodes;
            if ~isscalar(selectedNodes)
                ui.Dialog(app.UIFigure, 'warning', 'Selecione um único nó da árvore de medições para editar.');
                return
            end

            measurement = selectedNodes.NodeData;

            app.MeasLatitude.Value      = measurement.Latitude;
            app.MeasLongitude.Value     = measurement.Longitude;
            app.MeasAverageType.Value = measurement.AverageType;
            app.MeasLevel.Value        = measurement.FieldValue;
            app.MeasDate.Value = dateshift(measurement.Timestamp, 'start', 'day');
            app.MeasTime.Value          = char(string(measurement.Timestamp, 'HH:mm'));
            setEquipmentFields(app, measurement.SIADS)

            % O nó é atualizado (e não duplicado) quando o ícone "Adicionar" for acionado.
            app.EditingNode = selectedNodes;
            focus(app.MeasLatitude)
        end

        %-----------------------------------------------------------------%
        function deleteSelectedMeasurements(app)
            selectedNodes = app.AddedMeas.SelectedNodes;
            if isempty(selectedNodes)
                return
            end

            if ~isempty(app.EditingNode) && any(selectedNodes == app.EditingNode)
                app.EditingNode = [];
            end
            deletedMeasurements = [selectedNodes.NodeData];
            delete(selectedNodes)
            refreshMeasurementPlot(app)
            syncManualMeasurements(app, deletedMeasurements)
        end

        %-----------------------------------------------------------------%
        function timeOfDay = parseTimeOfDay(app, timeText)
            % Retorna duration (hora do dia) ou [] caso o texto não seja um HH:MM válido.
            timeOfDay = [];
            tokens    = regexp(strtrim(timeText), '^(\d{2}):(\d{2})$', 'tokens', 'once');
            if isempty(tokens)
                return
            end

            hm = str2double(tokens);
            if hm(1) > 23 || hm(2) > 59
                return
            end

            timeOfDay = duration(hm(1), hm(2), 0);
        end

        %-----------------------------------------------------------------%
        function htmlText = measurementNodeText(app, measurement)
            htmlText   = sprintf([ ...
                '<br><font style="font-size: 12px; font-weight: bold; color: #000000;">%.1f V/m</font><br>' ...
                '📡 %s (SIADS: %s)<br>' ...
                '🕒 %s<br>' ...
                '🌐 (%.6f°, %.6f°)<br>' ...
                '📊 Média %s<br><br>' ...
            ], measurement.FieldValue, measurement.Sensor, measurement.SIADS, char(measurement.Timestamp), measurement.Latitude, measurement.Longitude, lower(measurement.AverageType));
        end

        %-----------------------------------------------------------------%
        function saveMeasurements(app)
            % As medidas já foram registradas no projeto ao serem adicionadas; 
            % aqui são apenas exportadas para planilha (uma por estação e sensor).
            % A árvore exibe apenas as medidas da estação corrente, enquanto o 
            % projeto pode conter medidas de outras estações: nesse caso, o usuário 
            % escolhe entre exportar só as exibidas ou todas.
            if isempty(app.AddedMeas.Children)
                manualTable = model.ProjectBase.initializeCustomTable('MANUALMEASUREMENT');
            else
                manualTable = buildManualTable(app, nodeMeasurements(app));
            end

            projectTable = app.mainApp.projectData.modules.MONITORINGPLAN.manualMeasurement;
            otherTable   = projectTable(projectTable.Station ~= int32(app.StationId), :);

            if ~isempty(otherTable)
                if isempty(manualTable)
                    msgQuestion = sprintf([ ...
                        'Não há registro de medições para a estação nº %d. Contudo, o ' ...
                        'projeto possui outros %d registros relacionados a %d estações.<br><br>' ...
                        'Deseja gerar a planilha com todos os registros?' ...
                    ], app.StationId, height(otherTable), numel(unique(otherTable.Station)));

                    buttonList = {'Todos', 'Cancelar'};

                else
                    msgQuestion = sprintf([ ...
                        'Há registro de %d medições para a estação nº %d. Além disso, o ' ...
                        'projeto possui outros %d registros relacionados a %d estações.<br><br>' ...
                        'Deseja gerar a planilha com todos os registros?' ...
                    ], height(manualTable), app.StationId, height(otherTable), numel(unique(otherTable.Station)));

                    buttonList = {'Apenas exibidos', 'Todos', 'Cancelar'};
                end

                selection = ui.Dialog(app.UIFigure, 'uiconfirm', msgQuestion, buttonList, 1, numel(buttonList));

                switch selection
                    case 'Todos'
                        manualTable = projectTable;

                    case 'Cancelar'
                        return
                end
            end

            if isempty(manualTable)
                ui.Dialog(app.UIFigure, 'warning', 'Registre ao menos uma medição.');
                return
            end

            outputFiles = exportMeasurements(app, manualTable);

            if ~isempty(outputFiles)
                ui.Dialog(app.UIFigure, 'info', sprintf('Planilha(s) salva(s) em:\n%s', strjoin(outputFiles, newline)));
            end
        end

        %-----------------------------------------------------------------%
        function manualTable = buildManualTable(app, measurements)
            % Tabela no formato de app.projectData.modules.MONITORINGPLAN.manualMeasurement:
            % identificação da estação (nº), do sensor e as medidas informadas. 
            numRows = numel(measurements);

            manualTable = table( ...
                repmat(int32(app.StationId), numRows, 1), ...
                {measurements.Sensor}',                    ...
                {measurements.SIADS}',                     ...
                [measurements.Timestamp]',                 ...
                [measurements.Latitude]',                  ...
                [measurements.Longitude]',                 ...
                {measurements.AverageType}',               ...
                [measurements.FieldValue]',                ...
                'VariableNames', setdiff(model.ProjectBase.initializeCustomTable('MANUALMEASUREMENT').Properties.VariableNames, 'Hash', 'stable'));
            manualTable.Timestamp.Format = 'dd/MM/yyyy HH:mm:ss';
            manualTable = model.ProjectBase.computeHashColumn(manualTable, 'MANUALMEASUREMENT');
        end

        %-----------------------------------------------------------------%
        function stationTable = exportStationTable(app, manualTable)
            % Dados das estações de "manualTable" (coordenadas, município, UF e 
            % serviço) que não constam na própria tabela, com uma linha por estação.
            % Para a estação corrente, são os do formulário; para as demais, os das 
            % bases de referência (ver referenceStationInfo).
            stationIds  = unique(manualTable.Station, 'stable');
            numStations = numel(stationIds);

            stationTable = table( ...
                double(stationIds), nan(numStations, 1), nan(numStations, 1), ...
                repmat({''}, numStations, 1), repmat({''}, numStations, 1), repmat({''}, numStations, 1), ...
                'VariableNames', {'Station', 'Latitude', 'Longitude', 'Municipality', 'UF', 'Service'});

            for ii = 1:numStations
                if stationIds(ii) == int32(app.StationId)
                    stationInfo = struct( ...
                        'Latitude',     app.StationCoordinates.Latitude,  ...
                        'Longitude',    app.StationCoordinates.Longitude, ...
                        'Municipality', app.StationInfo.Municipality,     ...
                        'UF',           app.StationInfo.UF,               ...
                        'Service',      app.StationInfo.Service);
                else
                    stationInfo = referenceStationInfo(app, stationIds(ii));
                end

                stationTable.Latitude(ii)     = stationInfo.Latitude;
                stationTable.Longitude(ii)    = stationInfo.Longitude;
                stationTable.Municipality{ii} = stationInfo.Municipality;
                stationTable.UF{ii}           = stationInfo.UF;
                stationTable.Service{ii}      = stationInfo.Service;
            end
        end

        %-----------------------------------------------------------------%
        function stationInfo = referenceStationInfo(app, stationId)
            % Dados da estação obtidos da tabela de estações do PM-RNI ou, se 
            % ausente, do RFDataHub (vazios se não localizada em nenhuma das bases).
            stationInfo  = struct('Latitude', NaN, 'Longitude', NaN, 'Municipality', '', 'UF', '', 'Service', '');
            stationTable = app.mainApp.projectData.modules.MONITORINGPLAN.stationTable;

            if ~isempty(stationTable)
                stationIdx = find(double(stationTable.("Estação")) == double(stationId), 1);

                if ~isempty(stationIdx)
                    stationInfo = struct( ...
                        'Latitude',     stationTable.("Latitude")(stationIdx),                ...
                        'Longitude',    stationTable.("Longitude")(stationIdx),               ...
                        'Municipality', char(string(stationTable.("Município")(stationIdx))), ...
                        'UF',           char(string(stationTable.("UF")(stationIdx))),        ...
                        'Service',      char(string(stationTable.("Serviço")(stationIdx))));
                    return
                end
            end

            rfDataHub    = app.mainApp.rfDataHub;
            rfDataHubIdx = [];
            if stationId > 0
                rfDataHubIdx = find(rfDataHub.Station == stationId, 1);
            end

            if ~isempty(rfDataHubIdx)
                stationInfo.Latitude     = double(rfDataHub.Latitude(rfDataHubIdx));
                stationInfo.Longitude    = double(rfDataHub.Longitude(rfDataHubIdx));
                stationInfo.Municipality = char(string(rfDataHub.Location(rfDataHubIdx)));
                stationInfo.UF           = char(string(rfDataHub.State(rfDataHubIdx)));

                try
                    stationInfo.Service  = char(string(ws.eFiscaliza.serviceMapping(int16(rfDataHub.Service(rfDataHubIdx)))));
                catch
                end
            end
        end

        %-----------------------------------------------------------------%
        function plotAllStations(app, manualTable)
            % Plota as estações de "manualTable" e as suas medidas. Cada estação 
            % (marcador e círculo no entorno) possui cor própria, de forma a ser
            % distinguida no mapa e na legenda. Substitui o plot da estação 
            % visível, que deve ser restaurado em seguida (restoreVisibleStationPlot).
            delete(findobj(app.UIAxes.Children, 'Tag', 'Station'))
            delete(findobj(app.UIAxes.Children, 'Tag', 'StationROI'))
            delete(findobj(app.UIAxes.Children, 'Tag', 'MeasurementPoint'))
            delete(findobj(app.UIAxes.Children, 'Tag', 'Measures'))
            delete(findobj(app.UIAxes.Children, 'Tag', 'RiskMeasures'))

            generalSettings = app.mainApp.General;
            DIST_km         = generalSettings.context.MONITORINGPLAN.maxMeasurementDistanceKm;

            stationTable = exportStationTable(app, manualTable);

            measTable = table(manualTable.Latitude, manualTable.Longitude, manualTable.FieldValue, ...
                              'VariableNames', {'Latitude', 'Longitude', 'FieldValue'});

            limits = plot.draw.StationsWithMeasures(app.UIAxes, stationTable, measTable, DIST_km, generalSettings.context.MONITORINGPLAN.electricFieldStrengthThreshold, generalSettings);
            if ~isempty(limits)
                geolimits(app.UIAxes, limits{1}, limits{2})
            end

            plot.axes.StackingOrder.execute(app.UIAxes, 'ManualMeasurement')
        end

        %-----------------------------------------------------------------%
        function restoreVisibleStationPlot(app, axesLimits)
            % Replot da estação visível (e das suas medidas), preservando o 
            % enquadramento do mapa anterior a plotAllStations.
            if ~isvalid(app)
                return
            end

            plotStation(app, false)
            refreshMeasurementPlot(app)
            updateStationROI(app)
            geolimits(app.UIAxes, axesLimits{1}, axesLimits{2})
        end

        %-----------------------------------------------------------------%
        function croquiFile = exportCroquiImage(app, manualTable)
            % Imagem do que está em evidência em "AxesContainer". Se "manualTable" 
            % possuir medidas de outras estações, o mapa é temporariamente 
            % substituído por um com todas as estações e as suas medidas, 
            % sendo restaurado ao final (inclusive em caso de erro).
            croquiFile = '';

            if any(manualTable.Station ~= int32(app.StationId))
                axesLimits = {app.UIAxes.LatitudeLimits, app.UIAxes.LongitudeLimits};
                restoreObj = onCleanup(@() restoreVisibleStationPlot(app, axesLimits));

                plotAllStations(app, manualTable)
                drawnow
            else
                ensureMeasuresVisible(app)
            end
            pause(0.100)

            try
                tempFolder = app.mainApp.General.fileFolder.tempPath;
                croquiFile = fullfile(tempFolder, sprintf('Croqui_%d_%s.png', app.StationId, char(datetime('now', 'Format', 'yyyyMMdd_HHmmss'))));

                exportgraphics(app.AxesContainer, croquiFile, 'ContentType', 'image', 'Resolution', app.mainApp.General.reportLib.image.resolutionDpi, 'BackgroundColor', [0,0,0])
            catch
                croquiFile = '';
            end
        end

        %-----------------------------------------------------------------%
        function outputFiles = exportMeasurements(app, manualTable)
            % A planilha comporta um único sensor (e uma ou mais estações): havendo 
            % mais de um, é gerado um arquivo por sensor (sufixo numérico). Os 
            % dados das estações não constam em "manualTable", sendo obtidos 
            % por "exportStationTable".
            outputFiles   = {};
            appName       = class.Constants.appName;
            nameFormatMap = {'*.xlsx', 'Excel (*.xlsx)'};
            defaultName   = appEngine.util.DefaultFileName(app.mainApp.General.fileFolder.userPath, [appName '_ManualMeasurements']);
            outputFile    = ui.Dialog(app.UIFigure, 'uiputfile', '', nameFormatMap, defaultName);
            if isempty(outputFile)
                return
            end

            % O nome sugerido pode conter pontos (data e hora), induzindo a 
            % interpretação de parte dele como extensão do arquivo.
            if ~endsWith(outputFile, '.xlsx', 'IgnoreCase', true)
                outputFile = [outputFile '.xlsx'];
            end

            groupKeys = string(manualTable.SIADS);
            [~, ~, groupIdxs] = unique(groupKeys, 'stable');
            numGroups = max(groupIdxs);

            d = ui.Dialog(app.UIFigure, 'progressdlg', 'Em andamento a criação da planilha de medidas.');

            croquiFile = '';
            try
               templateFile = model.ManualMeasurementFile.templateFile(app.mainApp.rootFolder);
               croquiFile   = exportCroquiImage(app, manualTable);

               for ii = 1:numGroups
                    groupFile = outputFile;
                    if numGroups > 1
                        [folder, name, ext] = fileparts(outputFile);
                        groupFile = fullfile(folder, sprintf('%s_%d%s', name, ii, ext));
                    end

                    groupTable   = manualTable(groupIdxs == ii, :);
                    stationTable = exportStationTable(app, groupTable);
                    model.ManualMeasurementFile.write(groupTable, stationTable, app.mainApp.projectData, app.Context, groupFile, templateFile, croquiFile)
                    outputFiles{end+1} = groupFile; %#ok<AGROW>
               end
            catch ME
                ui.Dialog(app.UIFigure, 'error', ME.message);
            end

            if isfile(croquiFile)
                delete(croquiFile)
            end

            delete(d)
        end

        %-----------------------------------------------------------------%
        function openMeasurementFile(app)
            [fileFullPath, fileFolder] = ui.Dialog(app.UIFigure, 'uigetfile', '', {'*.xlsx', 'Excel (*.xlsx)'}, app.mainApp.General.fileFolder.lastVisited, {'MultiSelect', 'off'});
            if isempty(fileFullPath)
                return
            end
            ipcMainMatlabCallsHandler(app.mainApp, app, 'onUpdateLastVisitedFolder', fileFolder)

            if ~isempty(app.AddedMeas.Children)
                userSelection = ui.Dialog(app.UIFigure, 'uiconfirm', 'A(s) estação(ões) da planilha serão carregadas e as suas medidas adicionadas às já registradas no projeto (medidas idênticas são desconsideradas). Deseja continuar?', {'Sim', 'Não'}, 2, 2);
                if userSelection == "Não"
                    return
                end
            end

            d = ui.Dialog(app.UIFigure, 'progressdlg', 'Em andamento a leitura da planilha de medidas.');

            try
                data = model.ManualMeasurementFile.read(fileFullPath);
                applyImportedData(app, data)

            catch ME
                ui.Dialog(app.UIFigure, 'error', ME.message);
            end

            delete(d)
        end

        %-----------------------------------------------------------------%
        function applyImportedData(app, data)
            % A planilha pode conter medidas de várias estações, todas registradas 
            % no projeto (medidas idênticas, de mesmo "Hash", são descartadas). 
            % Na janela é exibida a primeira estação da planilha que seja localizada 
            % na tabela de referência do PM-RNI ou que possua coordenadas.
            displayIdx = [];
            stationIdx = [];
            for ii = 1:height(data.Stations)
                stationIdx = importedStationIndex(app, data.Stations.Station(ii));
                if ~isempty(stationIdx) || ~any(isnan([data.Stations.Latitude(ii), data.Stations.Longitude(ii)]))
                    displayIdx = ii;
                    break
                end
            end

            if isempty(displayIdx)
                error('Não foi possível identificar as coordenadas das estações da planilha.')
            end

            displayStation = data.Stations(displayIdx, :);
            if ~isempty(stationIdx)
                loadStationData(app, stationIdx)
            else
                % O serviço é obtido das bases de referência (PM-RNI ou RFDataHub) 
                % e, na ausência, do cabeçalho da planilha.
                stationService = referenceStationInfo(app, displayStation.Station).Service;
                if isempty(stationService)
                    stationService = data.Service;
                end

                app.StationIdx = [];
                app.StationId = double(displayStation.Station);
                app.StationLatitude.Value = displayStation.Latitude;
                app.StationLongitude.Value = displayStation.Longitude;
                app.StationInfo = struct('Service', stationService, 'Municipality', displayStation.Municipality{1}, 'UF', displayStation.UF{1});
                app.StationCoordinates = struct('Latitude', displayStation.Latitude, 'Longitude', displayStation.Longitude);
                updateStationNumber(app)
                updateLocationRefresh(app)
                updateLocationPanelLayout(app, 'off')
            end
            plotStation(app)

            [sensor, siads, msgWarning] = importedEquipment(app, data.Sensor, data.SIADS);

            measurements = data.Measurements;
            numRows      = height(measurements);

            manualTable = table( ...
                measurements.Station,       ...
                repmat({sensor},  numRows, 1), ...
                repmat({siads},   numRows, 1), ...
                measurements.Timestamp,     ...
                measurements.Latitude,      ...
                measurements.Longitude,     ...
                measurements.AverageType,   ...
                measurements.FieldValue,    ...
                'VariableNames', setdiff(model.ProjectBase.initializeCustomTable('MANUALMEASUREMENT').Properties.VariableNames, 'Hash', 'stable'));
            manualTable.Timestamp.Format = 'dd/MM/yyyy HH:mm:ss';
            manualTable = model.ProjectBase.computeHashColumn(manualTable, 'MANUALMEASUREMENT');

            % O registro no projeto substitui os conjuntos (estação + sensor) 
            % informados. Por isso, as medidas já registradas nos mesmos conjuntos 
            % são mantidas, descartando-se duplicidades pelo "Hash".
            projectTable = app.mainApp.projectData.modules.MONITORINGPLAN.manualMeasurement;
            if ~isempty(projectTable)
                projectKeys  = strcat(string(projectTable.Station), '|', string(projectTable.SIADS));
                importedKeys = unique(strcat(string(manualTable.Station), '|', string(manualTable.SIADS)));
                manualTable  = [projectTable(ismember(projectKeys, importedKeys), :); manualTable];
            end

            [~, uniqueIdxs] = unique(manualTable.Hash, 'stable');
            manualTable     = manualTable(uniqueIdxs, :);

            ipcMainMatlabCallsHandler(app.mainApp, app, 'onManualMeasurementChanged', manualTable)
            loadStationMeasurements(app)

            % Os campos do sensor e a data da medição são preenchidos para que o 
            % registro de novas medidas prossiga com o mesmo equipamento.
            setEquipmentFields(app, siads)
            app.MeasDate.Value = dateshift(data.Measurements.Timestamp(end), 'start', 'day');
            
            refreshMeasurementPlot(app)
            ensureMeasuresVisible(app)

            if ~isempty(msgWarning)
                ui.Dialog(app.UIFigure, 'warning', msgWarning);
            end
        end

        %-----------------------------------------------------------------%
        function stationIdx = importedStationIndex(app, stationId)
            % Índice da estação na tabela de referência do PM-RNI (vazio se ausente).
            stationIdx   = [];
            stationTable = app.mainApp.projectData.modules.MONITORINGPLAN.stationTable;

            if ~isempty(stationTable)
                stationIdx = find(double(stationTable.("Estação")) == double(stationId), 1);
            end
        end

        %-----------------------------------------------------------------%
        function [sensor, siads, msgWarning] = importedEquipment(app, sensorText, siads)
            % O equipamento é identificado pelo patrimônio SIADS na planilha de 
            % equipamentos. Caso não conste, são mantidos os dados da planilha importada.
            msgWarning = '';
            sensor     = sensorText;

            equipRow = app.EquipmentTable(strcmp(app.EquipmentTable.("Patrimônio SIADS"), char(siads)), :);
            if isempty(equipRow)
                msgWarning = sprintf('O patrimônio "%s" (medidor "%s") não consta na lista de equipamentos. As medidas foram registradas com os dados da planilha.', siads, sensorText);
                return
            end

            sensor = char(equipRow.MarcaModelo(1));
            siads  = char(equipRow.("Patrimônio SIADS")(1));
        end
    end


    % Callbacks that handle component events
    methods (Access = private)

        % Code that executes after component creation
        function startupFcn(app, mainApp, callingApp, context, stationIdx)
                       
            try
                appEngine.boot(app, app.Role, mainApp, callingApp)

                app.Context = context;
                applyJSCustomizations(app)
                initialValues(app, stationIdx)
                
            catch ME
                ui.Dialog(app.UIFigure, 'error', getReport(ME), 'CloseFcn', @(~,~)closeFcn(app));
            end
            
        end

        % Close request function: UIFigure
        function closeFcn(app, event)
            
            delete(app)
            
        end

        % Image clicked function: NextSelection, PreviousSelection
        function onStationNavigatorButtonClicked(app, event)
           
            if isempty(app.callingApp.UITable.Selection)
                return
            end

            idxStations         = app.callingApp.UITable.UserData;
            idxSelectedRow      = app.callingApp.UITable.Selection;
            idxMaxRow           = height(app.callingApp.UITable.Data);

            switch event.Source
                case app.PreviousSelection
                    idxNewRowSelection = idxSelectedRow - 1;
                case app.NextSelection
                    idxNewRowSelection = idxSelectedRow + 1;
            end

            if idxNewRowSelection < 1
                idxNewRowSelection = idxMaxRow;
            elseif idxNewRowSelection > idxMaxRow
                idxNewRowSelection = 1;
            end

            ipcMainMatlabCallsHandler(app.mainApp, app, 'onStationSelectionChanged', 'MONITORINGPLAN', idxNewRowSelection)
            loadSelectedStation(app, idxStations(idxNewRowSelection))

        end

        % Image clicked function: CancelEdition, ConfirmEdition, Refresh, 
        % ...and 1 other component
        function onStationLocationEditorButtonClicked(app, event)
            
           switch event.Source
                case app.Refresh
                    restoreStationCoordinates(app)

                case app.ToggleEditMode
                    if app.IsStationEditing
                        cancelStationEdition(app)
                    else
                        updateLocationPanelLayout(app, 'on')
                        focus(app.StationLatitude)
                    end

                case app.ConfirmEdition
                    confirmStationEdition(app)

                case app.CancelEdition
                    cancelStationEdition(app)
            end 

        end

        % Value changed function: StationLatitude
        function onStationCoordinatesValueChanged(app, event)
            
            plotStation(app, false)
            updateStationROI(app)

            switch event.Source
                case app.StationLatitude
                    focus(app.StationLongitude)

                case app.StationLongitude
                    focus(app.ConfirmEdition)
            end
            
        end

        % Value changed function: SensorId, SensorModel, SensorUnit
        function onSensorFieldValueChanged(app, event)
            
            switch event.Source
                case app.SensorUnit
                    updateEquipmentItems(app, 'UG')

                case app.SensorModel
                    updateEquipmentItems(app, 'MarcaModelo')

                case app.SensorId
                    updateEquipmentItems(app, 'SIADS')
            end
            
        end

        % Value changed function: MeasDate
        function onMeasDateValueChanged(app, event)
            
            if ~isnat(app.MeasDate.Value)
                focus(app.MeasTime)
            end
            
        end

        % Callback function: MeasTime, MeasTime
        function onMeasTimeValueChanging(app, event)

            % Também executada ao confirmar o valor (colar texto, Enter, perda 
            % de foco), garantindo que letras e dígitos excedentes sejam 
            % descartados. Mantém apenas dígitos e os agrupa em HH:MM, injetando ":" 
            % entre os grupos. Um dígito que não pode iniciar o grupo (hora > 2, 
            % minuto > 5) é completado com zero à esquerda, de modo que 
            % "909" resulte em "09:09". Hora > 23 é rejeitada (o segundo dígito 
            % passa a iniciar os minutos). O separador só é inserido ao digitar 
            % o dígito seguinte, o que permite apagá-lo com Backspace.
            % Ao confirmar um valor incompleto, completa com zeros à direita 
            % ("10:2" -> "10:20"), de modo que o resultado seja sempre um 
            % horário válido ou vazio.
            digits    = regexprep(event.Value, '\D', '');
            if strcmp(event.EventName, 'ValueChanged') && ~isempty(digits)
                digits = [digits repmat('0', 1, max(0, 4-numel(digits)))];
            end
            maxFirst  = [2 5];
            parts     = {};
            pos       = 1;

            for ii = 1:2
                if pos > numel(digits)
                    break
                end

                firstDigit = digits(pos);
                if str2double(firstDigit) > maxFirst(ii)
                    part = ['0' firstDigit];
                    pos  = pos+1;

                elseif pos < numel(digits)
                    part = digits(pos:pos+1);
                    pos  = pos+2;
                    if ii == 1 && str2double(part) > 23
                        part = ['0' firstDigit];
                        pos  = pos-1;
                    end

                else
                    part = firstDigit;
                    pos  = pos+1;
                end

                parts{end+1} = part; %#ok<AGROW>
            end

            formattedText = strjoin(parts, ':');
            if ~strcmp(formattedText, event.Value)
                app.MeasTime.Value = formattedText;
            end

        end

        % Image clicked function: AddMeasButton
        function onAddMeasurementButtonClicked(app, event)

            addMeasurement(app)
            
        end

        % Image clicked function: ExportButton, ImportButton
        function onMeasurementFileButtonClicked(app, event)
            
            switch event.Source
                case app.ExportButton
                    saveMeasurements(app)

                case app.ImportButton
                    openMeasurementFile(app)
            end

        end

        % Callback function: AddedMeas, DeleteNodeMenu
        function onMeasurementTreeInteraction(app, event)
            
            switch event.Source
                case app.DeleteNodeMenu
                    deleteSelectedMeasurements(app)

                case app.AddedMeas
                    updateMeasurementSelection(app)   
            end
            
        end
    end

    % Component initialization
    methods (Access = private)

        % Create UIFigure and components
        function createComponents(app, Container)

            % Get the file path for locating images
            pathToMLAPP = fileparts(mfilename('fullpath'));

            % Create UIFigure and hide until all components are created
            if isempty(Container)
                app.UIFigure = uifigure('Visible', 'off');
                app.UIFigure.AutoResizeChildren = 'off';
                app.UIFigure.Position = [100 100 1120 572];
                app.UIFigure.Name = 'monitorRNI';
                app.UIFigure.Icon = 'icon_48.png';
                app.UIFigure.Resize = 'off';
                app.UIFigure.CloseRequestFcn = createCallbackFcn(app, @closeFcn, true);

                app.Container = app.UIFigure;

            else
                children = Container.Children;
                if isa(Container, 'matlab.ui.Figure') && isprop(Container, 'RunningAppInstance') && isprop(Container.RunningAppInstance, 'jsBackDoor')
                    children(children == Container.RunningAppInstance.jsBackDoor) = [];
                end
                delete(children)

                app.UIFigure  = ancestor(Container, 'figure');
                app.Container = Container;
                if ~isprop(Container, 'RunningAppInstance')
                    addprop(app.Container, 'RunningAppInstance');
                end
                app.Container.RunningAppInstance = app;
                app.isDocked  = true;
            end

            % Create GridLayout
            app.GridLayout = uigridlayout(app.Container);
            app.GridLayout.ColumnWidth = {22, 185, 10, 172, 22, 22, 10, '1x', 24, 24};
            app.GridLayout.RowHeight = {44, 22, 69, 22, 122, 22, '1x', 22};
            app.GridLayout.ColumnSpacing = 5;
            app.GridLayout.RowSpacing = 5;
            app.GridLayout.Padding = [20 20 20 20];
            app.GridLayout.BackgroundColor = [1 1 1];

            % Create Title
            app.Title = uilabel(app.GridLayout);
            app.Title.VerticalAlignment = 'top';
            app.Title.FontSize = 15;
            app.Title.FontColor = [0.1294 0.2 0.2392];
            app.Title.Layout.Row = 1;
            app.Title.Layout.Column = [1 8];
            app.Title.Interpreter = 'html';
            app.Title.Text = {'<b>Registro manual de medições</b>'; '<font style="font-size: 11px;">Registre, importe e exporte medidas pontuais feitas no entorno da estação para compor a análise do PM-RNI</font>'};

            % Create PreviousSelection
            app.PreviousSelection = uiimage(app.GridLayout);
            app.PreviousSelection.ImageClickedFcn = createCallbackFcn(app, @onStationNavigatorButtonClicked, true);
            app.PreviousSelection.Layout.Row = 1;
            app.PreviousSelection.Layout.Column = 9;
            app.PreviousSelection.ImageSource = 'chevron-left.svg';

            % Create NextSelection
            app.NextSelection = uiimage(app.GridLayout);
            app.NextSelection.ImageClickedFcn = createCallbackFcn(app, @onStationNavigatorButtonClicked, true);
            app.NextSelection.Layout.Row = 1;
            app.NextSelection.Layout.Column = 10;
            app.NextSelection.ImageSource = 'chevron-right.svg';

            % Create StationLocationLabelGrid
            app.StationLocationLabelGrid = uigridlayout(app.GridLayout);
            app.StationLocationLabelGrid.ColumnWidth = {'1x', 18, 18, 0, 0};
            app.StationLocationLabelGrid.RowHeight = {22, '1x'};
            app.StationLocationLabelGrid.ColumnSpacing = 5;
            app.StationLocationLabelGrid.Padding = [0 0 0 0];
            app.StationLocationLabelGrid.Layout.Row = 2;
            app.StationLocationLabelGrid.Layout.Column = [1 2];
            app.StationLocationLabelGrid.BackgroundColor = [1 1 1];

            % Create StationLocationLabel
            app.StationLocationLabel = uilabel(app.StationLocationLabelGrid);
            app.StationLocationLabel.VerticalAlignment = 'bottom';
            app.StationLocationLabel.FontSize = 11;
            app.StationLocationLabel.FontColor = [0.1294 0.2 0.2392];
            app.StationLocationLabel.Layout.Row = 1;
            app.StationLocationLabel.Layout.Column = 1;
            app.StationLocationLabel.Text = 'Local de instalação:';

            % Create ToggleEditMode
            app.ToggleEditMode = uiimage(app.StationLocationLabelGrid);
            app.ToggleEditMode.ImageClickedFcn = createCallbackFcn(app, @onStationLocationEditorButtonClicked, true);
            app.ToggleEditMode.Layout.Row = 1;
            app.ToggleEditMode.Layout.Column = 3;
            app.ToggleEditMode.HorizontalAlignment = 'left';
            app.ToggleEditMode.ImageSource = 'Edit_32.png';

            % Create Refresh
            app.Refresh = uiimage(app.StationLocationLabelGrid);
            app.Refresh.ScaleMethod = 'none';
            app.Refresh.ImageClickedFcn = createCallbackFcn(app, @onStationLocationEditorButtonClicked, true);
            app.Refresh.Visible = 'off';
            app.Refresh.Layout.Row = 1;
            app.Refresh.Layout.Column = 2;
            app.Refresh.VerticalAlignment = 'bottom';
            app.Refresh.ImageSource = 'Refresh_18.png';

            % Create ConfirmEdition
            app.ConfirmEdition = uiimage(app.StationLocationLabelGrid);
            app.ConfirmEdition.ImageClickedFcn = createCallbackFcn(app, @onStationLocationEditorButtonClicked, true);
            app.ConfirmEdition.Enable = 'off';
            app.ConfirmEdition.Layout.Row = 1;
            app.ConfirmEdition.Layout.Column = 4;
            app.ConfirmEdition.VerticalAlignment = 'bottom';
            app.ConfirmEdition.ImageSource = 'Ok_32Green.png';

            % Create CancelEdition
            app.CancelEdition = uiimage(app.StationLocationLabelGrid);
            app.CancelEdition.ImageClickedFcn = createCallbackFcn(app, @onStationLocationEditorButtonClicked, true);
            app.CancelEdition.Enable = 'off';
            app.CancelEdition.Layout.Row = 1;
            app.CancelEdition.Layout.Column = 5;
            app.CancelEdition.VerticalAlignment = 'bottom';
            app.CancelEdition.ImageSource = 'Delete_32Red.png';

            % Create StationLocationPanel
            app.StationLocationPanel = uipanel(app.GridLayout);
            app.StationLocationPanel.Layout.Row = 3;
            app.StationLocationPanel.Layout.Column = [1 2];

            % Create StationLocationGrid
            app.StationLocationGrid = uigridlayout(app.StationLocationPanel);
            app.StationLocationGrid.ColumnWidth = {90, 90};
            app.StationLocationGrid.RowHeight = {22, 22};
            app.StationLocationGrid.RowSpacing = 5;
            app.StationLocationGrid.Padding = [10 10 10 5];
            app.StationLocationGrid.BackgroundColor = [1 1 1];

            % Create StationLatitudeLabel
            app.StationLatitudeLabel = uilabel(app.StationLocationGrid);
            app.StationLatitudeLabel.VerticalAlignment = 'bottom';
            app.StationLatitudeLabel.FontSize = 11;
            app.StationLatitudeLabel.Layout.Row = 1;
            app.StationLatitudeLabel.Layout.Column = 1;
            app.StationLatitudeLabel.Text = 'Latitude:';

            % Create StationLatitude
            app.StationLatitude = uieditfield(app.StationLocationGrid, 'numeric');
            app.StationLatitude.Limits = [-90 90];
            app.StationLatitude.ValueDisplayFormat = '%.6f';
            app.StationLatitude.ValueChangedFcn = createCallbackFcn(app, @onStationCoordinatesValueChanged, true);
            app.StationLatitude.Editable = 'off';
            app.StationLatitude.FontSize = 11;
            app.StationLatitude.Layout.Row = 2;
            app.StationLatitude.Layout.Column = 1;

            % Create StationLongitudeLabel
            app.StationLongitudeLabel = uilabel(app.StationLocationGrid);
            app.StationLongitudeLabel.VerticalAlignment = 'bottom';
            app.StationLongitudeLabel.FontSize = 11;
            app.StationLongitudeLabel.Layout.Row = 1;
            app.StationLongitudeLabel.Layout.Column = 2;
            app.StationLongitudeLabel.Text = 'Longitude:';

            % Create StationLongitude
            app.StationLongitude = uieditfield(app.StationLocationGrid, 'numeric');
            app.StationLongitude.Limits = [-180 180];
            app.StationLongitude.ValueDisplayFormat = '%.6f';
            app.StationLongitude.Editable = 'off';
            app.StationLongitude.FontSize = 11;
            app.StationLongitude.Layout.Row = 2;
            app.StationLongitude.Layout.Column = 2;

            % Create SensorLabel
            app.SensorLabel = uilabel(app.GridLayout);
            app.SensorLabel.VerticalAlignment = 'bottom';
            app.SensorLabel.FontSize = 11;
            app.SensorLabel.FontColor = [0.1294 0.2 0.2392];
            app.SensorLabel.Layout.Row = 4;
            app.SensorLabel.Layout.Column = [1 2];
            app.SensorLabel.Text = 'Sensor:';

            % Create SensorPanel
            app.SensorPanel = uipanel(app.GridLayout);
            app.SensorPanel.Layout.Row = 5;
            app.SensorPanel.Layout.Column = [1 2];

            % Create SensorGrid
            app.SensorGrid = uigridlayout(app.SensorPanel);
            app.SensorGrid.ColumnWidth = {70, '100x'};
            app.SensorGrid.RowHeight = {22, 22, 22, 22};
            app.SensorGrid.RowSpacing = 5;
            app.SensorGrid.Padding = [10 10 10 5];
            app.SensorGrid.BackgroundColor = [1 1 1];

            % Create SensorUnitLabel
            app.SensorUnitLabel = uilabel(app.SensorGrid);
            app.SensorUnitLabel.VerticalAlignment = 'bottom';
            app.SensorUnitLabel.FontSize = 11;
            app.SensorUnitLabel.Layout.Row = 1;
            app.SensorUnitLabel.Layout.Column = 1;
            app.SensorUnitLabel.Text = 'Unidade:';

            % Create SensorUnit
            app.SensorUnit = uidropdown(app.SensorGrid);
            app.SensorUnit.Items = {};
            app.SensorUnit.ValueChangedFcn = createCallbackFcn(app, @onSensorFieldValueChanged, true);
            app.SensorUnit.FontSize = 11;
            app.SensorUnit.BackgroundColor = [1 1 1];
            app.SensorUnit.Layout.Row = 2;
            app.SensorUnit.Layout.Column = 1;
            app.SensorUnit.Value = {};

            % Create SensorModelLabel
            app.SensorModelLabel = uilabel(app.SensorGrid);
            app.SensorModelLabel.VerticalAlignment = 'bottom';
            app.SensorModelLabel.FontSize = 11;
            app.SensorModelLabel.Layout.Row = 1;
            app.SensorModelLabel.Layout.Column = 2;
            app.SensorModelLabel.Text = 'Marca/Modelo:';

            % Create SensorModel
            app.SensorModel = uidropdown(app.SensorGrid);
            app.SensorModel.Items = {};
            app.SensorModel.ValueChangedFcn = createCallbackFcn(app, @onSensorFieldValueChanged, true);
            app.SensorModel.FontSize = 11;
            app.SensorModel.BackgroundColor = [1 1 1];
            app.SensorModel.Layout.Row = 2;
            app.SensorModel.Layout.Column = 2;
            app.SensorModel.Value = {};

            % Create SensorIdLabel
            app.SensorIdLabel = uilabel(app.SensorGrid);
            app.SensorIdLabel.VerticalAlignment = 'bottom';
            app.SensorIdLabel.FontSize = 11;
            app.SensorIdLabel.Layout.Row = 3;
            app.SensorIdLabel.Layout.Column = [1 2];
            app.SensorIdLabel.Text = 'Identificação:';

            % Create SensorId
            app.SensorId = uidropdown(app.SensorGrid);
            app.SensorId.Items = {};
            app.SensorId.ValueChangedFcn = createCallbackFcn(app, @onSensorFieldValueChanged, true);
            app.SensorId.FontSize = 11;
            app.SensorId.BackgroundColor = [1 1 1];
            app.SensorId.Layout.Row = 4;
            app.SensorId.Layout.Column = [1 2];
            app.SensorId.Value = {};

            % Create MeasLabel
            app.MeasLabel = uilabel(app.GridLayout);
            app.MeasLabel.VerticalAlignment = 'bottom';
            app.MeasLabel.FontSize = 11;
            app.MeasLabel.FontColor = [0.1294 0.2 0.2392];
            app.MeasLabel.Layout.Row = 6;
            app.MeasLabel.Layout.Column = [1 2];
            app.MeasLabel.Text = 'Medição:';

            % Create MeasPanel
            app.MeasPanel = uipanel(app.GridLayout);
            app.MeasPanel.Layout.Row = 7;
            app.MeasPanel.Layout.Column = [1 2];

            % Create MeasGrid
            app.MeasGrid = uigridlayout(app.MeasPanel);
            app.MeasGrid.ColumnWidth = {92, 90};
            app.MeasGrid.RowHeight = {20, 22, 22, 22, 22, 22};
            app.MeasGrid.RowSpacing = 5;
            app.MeasGrid.Padding = [9 10 9 5];
            app.MeasGrid.BackgroundColor = [1 1 1];

            % Create MeasDateLabel
            app.MeasDateLabel = uilabel(app.MeasGrid);
            app.MeasDateLabel.VerticalAlignment = 'bottom';
            app.MeasDateLabel.FontSize = 11;
            app.MeasDateLabel.Layout.Row = 1;
            app.MeasDateLabel.Layout.Column = 1;
            app.MeasDateLabel.Text = 'Data:';

            % Create MeasDate
            app.MeasDate = uidatepicker(app.MeasGrid);
            app.MeasDate.DisplayFormat = 'dd/MM/yyyy';
            app.MeasDate.ValueChangedFcn = createCallbackFcn(app, @onMeasDateValueChanged, true);
            app.MeasDate.FontSize = 11;
            app.MeasDate.Placeholder = 'dd/mm/yyyy';
            app.MeasDate.Layout.Row = 2;
            app.MeasDate.Layout.Column = 1;

            % Create MeasTimeLabel
            app.MeasTimeLabel = uilabel(app.MeasGrid);
            app.MeasTimeLabel.VerticalAlignment = 'bottom';
            app.MeasTimeLabel.FontSize = 11;
            app.MeasTimeLabel.Layout.Row = 1;
            app.MeasTimeLabel.Layout.Column = 2;
            app.MeasTimeLabel.Text = 'Hora:';

            % Create MeasTime
            app.MeasTime = uieditfield(app.MeasGrid, 'text');
            app.MeasTime.CharacterLimits = [0 5];
            app.MeasTime.ValueChangedFcn = createCallbackFcn(app, @onMeasTimeValueChanging, true);
            app.MeasTime.ValueChangingFcn = createCallbackFcn(app, @onMeasTimeValueChanging, true);
            app.MeasTime.HorizontalAlignment = 'right';
            app.MeasTime.FontSize = 11;
            app.MeasTime.Placeholder = 'HH:MM';
            app.MeasTime.Layout.Row = 2;
            app.MeasTime.Layout.Column = 2;

            % Create MeasLatitudeLabel
            app.MeasLatitudeLabel = uilabel(app.MeasGrid);
            app.MeasLatitudeLabel.VerticalAlignment = 'bottom';
            app.MeasLatitudeLabel.FontSize = 11;
            app.MeasLatitudeLabel.Layout.Row = 3;
            app.MeasLatitudeLabel.Layout.Column = 1;
            app.MeasLatitudeLabel.Text = 'Latitude:';

            % Create MeasLatitude
            app.MeasLatitude = uieditfield(app.MeasGrid, 'numeric');
            app.MeasLatitude.Limits = [-90 90];
            app.MeasLatitude.ValueDisplayFormat = '%.6f';
            app.MeasLatitude.AllowEmpty = 'on';
            app.MeasLatitude.FontSize = 11;
            app.MeasLatitude.Layout.Row = 4;
            app.MeasLatitude.Layout.Column = 1;
            app.MeasLatitude.Value = [];

            % Create MeasLongitudeLabel
            app.MeasLongitudeLabel = uilabel(app.MeasGrid);
            app.MeasLongitudeLabel.VerticalAlignment = 'bottom';
            app.MeasLongitudeLabel.FontSize = 11;
            app.MeasLongitudeLabel.Layout.Row = 3;
            app.MeasLongitudeLabel.Layout.Column = 2;
            app.MeasLongitudeLabel.Text = 'Longitude:';

            % Create MeasLongitude
            app.MeasLongitude = uieditfield(app.MeasGrid, 'numeric');
            app.MeasLongitude.Limits = [-180 180];
            app.MeasLongitude.ValueDisplayFormat = '%.6f';
            app.MeasLongitude.AllowEmpty = 'on';
            app.MeasLongitude.FontSize = 11;
            app.MeasLongitude.Layout.Row = 4;
            app.MeasLongitude.Layout.Column = 2;
            app.MeasLongitude.Value = [];

            % Create MeasAverageTypeLabel
            app.MeasAverageTypeLabel = uilabel(app.MeasGrid);
            app.MeasAverageTypeLabel.VerticalAlignment = 'bottom';
            app.MeasAverageTypeLabel.FontSize = 11;
            app.MeasAverageTypeLabel.Layout.Row = 5;
            app.MeasAverageTypeLabel.Layout.Column = 1;
            app.MeasAverageTypeLabel.Text = 'Tipo de média:';

            % Create MeasAverageType
            app.MeasAverageType = uidropdown(app.MeasGrid);
            app.MeasAverageType.Items = {'', 'Espacial', 'Temporal'};
            app.MeasAverageType.FontSize = 11;
            app.MeasAverageType.BackgroundColor = [1 1 1];
            app.MeasAverageType.Layout.Row = 6;
            app.MeasAverageType.Layout.Column = 1;
            app.MeasAverageType.Value = '';

            % Create MeasLevelLabel
            app.MeasLevelLabel = uilabel(app.MeasGrid);
            app.MeasLevelLabel.VerticalAlignment = 'bottom';
            app.MeasLevelLabel.FontSize = 11;
            app.MeasLevelLabel.Layout.Row = 5;
            app.MeasLevelLabel.Layout.Column = 2;
            app.MeasLevelLabel.Text = 'Nível (V/m):';

            % Create MeasLevel
            app.MeasLevel = uieditfield(app.MeasGrid, 'numeric');
            app.MeasLevel.Limits = [0 Inf];
            app.MeasLevel.ValueDisplayFormat = '%.1f';
            app.MeasLevel.AllowEmpty = 'on';
            app.MeasLevel.FontSize = 11;
            app.MeasLevel.Layout.Row = 6;
            app.MeasLevel.Layout.Column = 2;
            app.MeasLevel.Value = [];

            % Create AddMeasButtonLabel
            app.AddMeasButtonLabel = uilabel(app.GridLayout);
            app.AddMeasButtonLabel.FontSize = 11;
            app.AddMeasButtonLabel.FontWeight = 'bold';
            app.AddMeasButtonLabel.FontColor = [0.4 0.5882 0.1529];
            app.AddMeasButtonLabel.Layout.Row = 8;
            app.AddMeasButtonLabel.Layout.Column = 2;
            app.AddMeasButtonLabel.Text = 'Adicionar medição';

            % Create AddMeasButton
            app.AddMeasButton = uiimage(app.GridLayout);
            app.AddMeasButton.ScaleMethod = 'none';
            app.AddMeasButton.ImageClickedFcn = createCallbackFcn(app, @onAddMeasurementButtonClicked, true);
            app.AddMeasButton.Layout.Row = 8;
            app.AddMeasButton.Layout.Column = [1 2];
            app.AddMeasButton.HorizontalAlignment = 'left';
            app.AddMeasButton.ImageSource = 'Add_16.png';

            % Create AddedMeasLabel
            app.AddedMeasLabel = uilabel(app.GridLayout);
            app.AddedMeasLabel.VerticalAlignment = 'bottom';
            app.AddedMeasLabel.FontSize = 11;
            app.AddedMeasLabel.FontColor = [0.1294 0.2 0.2392];
            app.AddedMeasLabel.Layout.Row = 2;
            app.AddedMeasLabel.Layout.Column = 4;
            app.AddedMeasLabel.Text = 'Medições registradas:';

            % Create ImportButton
            app.ImportButton = uiimage(app.GridLayout);
            app.ImportButton.ScaleMethod = 'none';
            app.ImportButton.ImageClickedFcn = createCallbackFcn(app, @onMeasurementFileButtonClicked, true);
            app.ImportButton.Layout.Row = 2;
            app.ImportButton.Layout.Column = 5;
            app.ImportButton.ImageSource = 'Import_16.png';

            % Create ExportButton
            app.ExportButton = uiimage(app.GridLayout);
            app.ExportButton.ScaleMethod = 'none';
            app.ExportButton.ImageClickedFcn = createCallbackFcn(app, @onMeasurementFileButtonClicked, true);
            app.ExportButton.Layout.Row = 2;
            app.ExportButton.Layout.Column = 6;
            app.ExportButton.ImageSource = 'Export_16.png';

            % Create AddedMeas
            app.AddedMeas = uitree(app.GridLayout);
            app.AddedMeas.SelectionChangedFcn = createCallbackFcn(app, @onMeasurementTreeInteraction, true);
            app.AddedMeas.FontSize = 10;
            app.AddedMeas.FontColor = [0.502 0.502 0.502];
            app.AddedMeas.Layout.Row = [3 7];
            app.AddedMeas.Layout.Column = [4 6];

            % Create AxesContainer
            app.AxesContainer = uipanel(app.GridLayout);
            app.AxesContainer.AutoResizeChildren = 'off';
            app.AxesContainer.BorderType = 'none';
            app.AxesContainer.BackgroundColor = [0 0 0];
            app.AxesContainer.Layout.Row = [3 7];
            app.AxesContainer.Layout.Column = [8 10];

            % Create TreeContextMenu
            app.TreeContextMenu = uicontextmenu(app.UIFigure);

            % Create DeleteNodeMenu
            app.DeleteNodeMenu = uimenu(app.TreeContextMenu);
            app.DeleteNodeMenu.MenuSelectedFcn = createCallbackFcn(app, @onMeasurementTreeInteraction, true);
            app.DeleteNodeMenu.Text = '❌ Excluir';

            % Show the figure after all components are created
            app.UIFigure.Visible = 'on';
        end
    end

    % App creation and deletion
    methods (Access = public)

        % Construct app
        function app = dockManualMeasurement_exported(Container, varargin)

            % Create UIFigure and components
            createComponents(app, Container)

            % Execute the startup function
            runStartupFcn(app, @(app)startupFcn(app, varargin{:}))

            if nargout == 0
                clear app
            end
        end

        % Code that executes before app deletion
        function delete(app)

            % Delete UIFigure when app is deleted
            if app.isDocked
                children = app.Container.Children;
                if isa(app.Container, 'matlab.ui.Figure') && isprop(app.Container, 'RunningAppInstance') && isprop(app.Container.RunningAppInstance, 'jsBackDoor')
                    children(children == app.Container.RunningAppInstance.jsBackDoor) = [];
                end
                delete(children)
            else
                delete(app.UIFigure)
            end
        end
    end
end
