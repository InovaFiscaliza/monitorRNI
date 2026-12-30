classdef dockExternalData_exported < matlab.apps.AppBase

    % Properties that correspond to app components
    properties (Access = public)
        UIFigure                  matlab.ui.Figure
        GridLayout                matlab.ui.container.GridLayout
        Panel                     matlab.ui.container.Panel
        GridLayout2               matlab.ui.container.GridLayout
        AddNewPointCancel         matlab.ui.control.Image
        AddNewPointConfirm        matlab.ui.control.Image
        NewPointDescription       matlab.ui.control.EditField
        NewPointDescriptionLabel  matlab.ui.control.Label
        NewPointStation           matlab.ui.control.NumericEditField
        NewPointStationLabel      matlab.ui.control.Label
        NewPointTypeLabel         matlab.ui.control.Label
        NewPointType              matlab.ui.control.DropDown
        NewPointLongitude         matlab.ui.control.NumericEditField
        NewPointLongitudeLabel    matlab.ui.control.Label
        NewPointLatitudeLabel     matlab.ui.control.Label
        NewPointLatitude          matlab.ui.control.NumericEditField
        PointListLabel            matlab.ui.control.Label
    end

    
    properties (Access = private)
        %-----------------------------------------------------------------%
        Role = 'secondaryDockApp'
        Context = ''
        ClickedPoint = struct('Latitude', [], 'Longitude', [])
    end


    properties (Access = public)
        %-----------------------------------------------------------------%
        Container
        isDocked = true
        mainApp
        callingApp
    end


    methods (Access = private)
        %-----------------------------------------------------------------%
        function centerOnCallingWindow(app)
            % No modo Debug (padrão no ambiente MATLAB), o popup é uma janela
            % própria, criada no canto inferior esquerdo da tela. Ela é mantida
            % solta, no tamanho do formulário (independentemente das preferências
            % do MATLAB), e posicionada no centro da janela que o abriu. No modo
            % normal, o modal HTML já é centralizado.
            hFigure = app.callingApp.UIFigure;
            if app.UIFigure ~= hFigure
                figureSize = [211 267];
                app.UIFigure.WindowStyle = 'normal';
                app.UIFigure.WindowState = 'normal';
                app.UIFigure.Position    = [hFigure.Position(1:2) + (hFigure.Position(3:4) - figureSize) / 2, figureSize];
            end
        end

        %-----------------------------------------------------------------%
        function fillExistingPoint(app, pointIdx)
            point = app.mainApp.projectData.modules.(app.Context).pointsTable(pointIdx, :);

            pointType = char(string(point.Type));
            if ismember(pointType, app.NewPointType.Items)
                app.NewPointType.Value = pointType;
            end

            if strcmp(pointType, 'Estação')
                app.NewPointStation.Value = double(point.Station);
            end

            app.NewPointLatitude.Value    = point.Latitude;
            app.NewPointLongitude.Value   = point.Longitude;
            app.NewPointDescription.Value = char(string(point.Description));
        end

        %-----------------------------------------------------------------%
        function updateStationFieldLayout(app)
            % O nº da estação é exibido apenas para o tipo "Estação".
            isStation = strcmp(app.NewPointType.Value, 'Estação');
            set([app.NewPointStationLabel, app.NewPointStation], 'Visible', isStation)

            % Sem estação, "Tipo" ocupa toda a largura, como "Descrição".
            if isStation
                app.NewPointType.Layout.Column = 1;
            else
                app.NewPointType.Layout.Column = [1 3];
            end
        end

        %-----------------------------------------------------------------%
        function confirmPoint(app)
            % Cadastra o ponto (ou localiza o já existente) e abre o
            % auxApp.dockManualMeasurement nele.
            station = -1;
            if strcmp(app.NewPointType.Value, 'Estação')
                station = app.NewPointStation.Value;
            end

            [msgWarning, pointIdx] = addPoint(app.callingApp, app.NewPointType.Value, station, app.NewPointLatitude.Value, app.NewPointLongitude.Value, app.NewPointDescription.Value);
            if isempty(pointIdx)
                ui.Dialog(app.UIFigure, 'warning', msgWarning);
                return
            end

            % Referências copiadas antes de "app" ser excluído.
            hMainApp    = app.mainApp;
            hCallingApp = app.callingApp;
            context     = app.Context;

            selectPoint(hCallingApp, pointIdx)
            closeDock(app)
            ipcMainMatlabOpenPopupApp(hMainApp, hCallingApp, 'ManualMeasurement', context, pointIdx)
        end

        %-----------------------------------------------------------------%
        function closeDock(app)
            % Em modo dock, o popup é um modal HTML, que é fechado pelo
            % próprio JavaScript.
            if app.isDocked
                sendEventToHTMLSource(app.callingApp.jsBackDoor, 'closePopupAppRequest', struct('dataTag', app.GridLayout.UserData.id))
            end
            delete(app)
        end
    end
    

    % Callbacks that handle component events
    methods (Access = private)

        % Code that executes after component creation
        function startupFcn(app, mainApp, callingApp, varargin)

            % "varargin" recebe o contexto e a referência do ponto clicado no 
            % plot: {context, pointIdx} para pontos (linha de "pointsTable") ou 
            % {context, [], customPoint} para medidas.
            try
                appEngine.boot(app, app.Role, mainApp, callingApp)
                centerOnCallingWindow(app)

                app.NewPointType.Items = [{''}; app.mainApp.General.context.EXTERNALREQUEST.locationType];

                [app.Context, pointIdx] = varargin{1:2};
                if isempty(pointIdx)
                    point = varargin{3};
                    app.NewPointLatitude.Value  = point.Latitude;
                    app.NewPointLongitude.Value = point.Longitude;
                else
                    fillExistingPoint(app, pointIdx)
                end
                app.ClickedPoint = struct('Latitude', app.NewPointLatitude.Value, 'Longitude', app.NewPointLongitude.Value);
                updateStationFieldLayout(app)
                
            catch ME
                ui.Dialog(app.UIFigure, 'error', getReport(ME), 'CloseFcn', @(~,~)closeFcn(app));
            end
            
        end

        % Close request function: UIFigure
        function closeFcn(app, event)
            
            delete(app)
            
        end

        % Image clicked function: AddNewPointCancel, AddNewPointConfirm
        function onNewPointButtonClicked(app, event)

            switch event.Source
                case app.AddNewPointConfirm
                    confirmPoint(app)

                case app.AddNewPointCancel
                    closeDock(app)
            end

        end

        % Value changed function: NewPointType
        function onNewPointTypeValueChanged(app, event)

            updateStationFieldLayout(app)

            if strcmp(app.NewPointType.Value, 'Estação')
                % As coordenadas passam a ser as da estação informada.
                app.NewPointStation.Value = [];
                set([app.NewPointLatitude, app.NewPointLongitude], 'Value', [], 'Enable', 'off')
                focus(app.NewPointStation)

            else
                set([app.NewPointLatitude, app.NewPointLongitude], 'Enable', 'on')
                app.NewPointLatitude.Value  = app.ClickedPoint.Latitude;
                app.NewPointLongitude.Value = app.ClickedPoint.Longitude;
            end

        end

        % Value changed function: NewPointStation
        function onNewPointStationValueChanged(app, event)

            [latitude, longitude] = findStationCoordinates(app.callingApp, app.NewPointStation.Value);

            if ~isempty(latitude)
                set(app.NewPointLatitude,  'Value', latitude,  'Enable', 'on')
                set(app.NewPointLongitude, 'Value', longitude, 'Enable', 'on')

            else
                set([app.NewPointLatitude, app.NewPointLongitude], 'Value', [], 'Enable', 'off')
            end

        end

        % Value changed function: NewPointLatitude
        function onNewPointLatitudeValueChanged(app, event)

            focus(app.NewPointLongitude)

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
                app.UIFigure.Color = [1 1 1];
                app.UIFigure.Position = [100 100 211 267];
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
            app.GridLayout.ColumnWidth = {'1x'};
            app.GridLayout.RowHeight = {35, 205};
            app.GridLayout.RowSpacing = 5;
            app.GridLayout.Padding = [10.5 10 10.5 10];
            app.GridLayout.BackgroundColor = [1 1 1];

            % Create PointListLabel
            app.PointListLabel = uilabel(app.GridLayout);
            app.PointListLabel.VerticalAlignment = 'bottom';
            app.PointListLabel.FontSize = 11;
            app.PointListLabel.Layout.Row = 1;
            app.PointListLabel.Layout.Column = 1;
            app.PointListLabel.Interpreter = 'html';
            app.PointListLabel.Text = {'Pontos sob análise:'; '<font style="color: gray; font-size: 10px;">Detalhes do ponto de referência</font>'};

            % Create Panel
            app.Panel = uipanel(app.GridLayout);
            app.Panel.BackgroundColor = [1 1 1];
            app.Panel.Layout.Row = 2;
            app.Panel.Layout.Column = 1;

            % Create GridLayout2
            app.GridLayout2 = uigridlayout(app.Panel);
            app.GridLayout2.ColumnWidth = {'1x', '0.5x', '0.5x'};
            app.GridLayout2.RowHeight = {22, 22, 22, 22, 22, 22, 22};
            app.GridLayout2.ColumnSpacing = 0;
            app.GridLayout2.RowSpacing = 5;
            app.GridLayout2.BackgroundColor = [1 1 1];

            % Create NewPointLatitude
            app.NewPointLatitude = uieditfield(app.GridLayout2, 'numeric');
            app.NewPointLatitude.Limits = [-90 90];
            app.NewPointLatitude.ValueDisplayFormat = '%.6f';
            app.NewPointLatitude.AllowEmpty = 'on';
            app.NewPointLatitude.ValueChangedFcn = createCallbackFcn(app, @onNewPointLatitudeValueChanged, true);
            app.NewPointLatitude.HorizontalAlignment = 'left';
            app.NewPointLatitude.FontSize = 11;
            app.NewPointLatitude.Layout.Row = 2;
            app.NewPointLatitude.Layout.Column = 1;
            app.NewPointLatitude.Value = [];

            % Create NewPointLatitudeLabel
            app.NewPointLatitudeLabel = uilabel(app.GridLayout2);
            app.NewPointLatitudeLabel.VerticalAlignment = 'bottom';
            app.NewPointLatitudeLabel.FontSize = 10;
            app.NewPointLatitudeLabel.Layout.Row = 1;
            app.NewPointLatitudeLabel.Layout.Column = 1;
            app.NewPointLatitudeLabel.Text = 'Latitude:';

            % Create NewPointLongitudeLabel
            app.NewPointLongitudeLabel = uilabel(app.GridLayout2);
            app.NewPointLongitudeLabel.VerticalAlignment = 'bottom';
            app.NewPointLongitudeLabel.FontSize = 10;
            app.NewPointLongitudeLabel.Layout.Row = 1;
            app.NewPointLongitudeLabel.Layout.Column = [2 3];
            app.NewPointLongitudeLabel.Text = 'Longitude:';

            % Create NewPointLongitude
            app.NewPointLongitude = uieditfield(app.GridLayout2, 'numeric');
            app.NewPointLongitude.Limits = [-180 180];
            app.NewPointLongitude.ValueDisplayFormat = '%.6f';
            app.NewPointLongitude.AllowEmpty = 'on';
            app.NewPointLongitude.HorizontalAlignment = 'left';
            app.NewPointLongitude.FontSize = 11;
            app.NewPointLongitude.Layout.Row = 2;
            app.NewPointLongitude.Layout.Column = [2 3];
            app.NewPointLongitude.Value = [];

            % Create NewPointType
            app.NewPointType = uidropdown(app.GridLayout2);
            app.NewPointType.Items = {};
            app.NewPointType.ValueChangedFcn = createCallbackFcn(app, @onNewPointTypeValueChanged, true);
            app.NewPointType.FontSize = 11;
            app.NewPointType.BackgroundColor = [1 1 1];
            app.NewPointType.Layout.Row = 4;
            app.NewPointType.Layout.Column = [1 3];
            app.NewPointType.Value = {};

            % Create NewPointTypeLabel
            app.NewPointTypeLabel = uilabel(app.GridLayout2);
            app.NewPointTypeLabel.VerticalAlignment = 'bottom';
            app.NewPointTypeLabel.FontSize = 10;
            app.NewPointTypeLabel.Layout.Row = 3;
            app.NewPointTypeLabel.Layout.Column = 1;
            app.NewPointTypeLabel.Text = 'Tipo:';

            % Create NewPointStationLabel
            app.NewPointStationLabel = uilabel(app.GridLayout2);
            app.NewPointStationLabel.VerticalAlignment = 'bottom';
            app.NewPointStationLabel.FontSize = 10;
            app.NewPointStationLabel.Visible = 'off';
            app.NewPointStationLabel.Layout.Row = 3;
            app.NewPointStationLabel.Layout.Column = [2 3];
            app.NewPointStationLabel.Text = 'Estação:';

            % Create NewPointStation
            app.NewPointStation = uieditfield(app.GridLayout2, 'numeric');
            app.NewPointStation.Limits = [-1 Inf];
            app.NewPointStation.RoundFractionalValues = 'on';
            app.NewPointStation.ValueDisplayFormat = '%d';
            app.NewPointStation.AllowEmpty = 'on';
            app.NewPointStation.ValueChangedFcn = createCallbackFcn(app, @onNewPointStationValueChanged, true);
            app.NewPointStation.HorizontalAlignment = 'left';
            app.NewPointStation.FontSize = 11;
            app.NewPointStation.Visible = 'off';
            app.NewPointStation.Layout.Row = 4;
            app.NewPointStation.Layout.Column = [2 3];
            app.NewPointStation.Value = [];

            % Create NewPointDescriptionLabel
            app.NewPointDescriptionLabel = uilabel(app.GridLayout2);
            app.NewPointDescriptionLabel.VerticalAlignment = 'bottom';
            app.NewPointDescriptionLabel.FontSize = 10;
            app.NewPointDescriptionLabel.Layout.Row = 5;
            app.NewPointDescriptionLabel.Layout.Column = 1;
            app.NewPointDescriptionLabel.Text = 'Descrição:';

            % Create NewPointDescription
            app.NewPointDescription = uieditfield(app.GridLayout2, 'text');
            app.NewPointDescription.FontSize = 11;
            app.NewPointDescription.Layout.Row = 6;
            app.NewPointDescription.Layout.Column = [1 3];

            % Create AddNewPointConfirm
            app.AddNewPointConfirm = uiimage(app.GridLayout2);
            app.AddNewPointConfirm.ImageClickedFcn = createCallbackFcn(app, @onNewPointButtonClicked, true);
            app.AddNewPointConfirm.Layout.Row = 7;
            app.AddNewPointConfirm.Layout.Column = 3;
            app.AddNewPointConfirm.ImageSource = 'Ok_32Green.png';

            % Create AddNewPointCancel
            app.AddNewPointCancel = uiimage(app.GridLayout2);
            app.AddNewPointCancel.ImageClickedFcn = createCallbackFcn(app, @onNewPointButtonClicked, true);
            app.AddNewPointCancel.Layout.Row = 7;
            app.AddNewPointCancel.Layout.Column = 2;
            app.AddNewPointCancel.ImageSource = 'Delete_32Red.png';

            % Show the figure after all components are created
            app.UIFigure.Visible = 'on';
        end
    end

    % App creation and deletion
    methods (Access = public)

        % Construct app
        function app = dockExternalData_exported(Container, varargin)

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
