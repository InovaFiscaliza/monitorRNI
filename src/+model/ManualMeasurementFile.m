classdef (Abstract) ManualMeasurementFile

    % ## model.ManualMeasurementFile ##
    % Gravação e leitura da planilha "Tabela de Resultados de Medição da 
    % Exposição Humana a CEMRF" (aba "Tabela de Medições"), utilizada para
    % registrar as medidas inseridas manualmente em auxApp.dockManualMeasurement.
    %
    % A planilha modelo acompanha o app (pasta "resources") e possui 14 linhas 
    % de medidas (B9:O22). Caso haja mais medidas, linhas são inseridas antes 
    % do rodapé - operação que demanda o Excel instalado (Windows).
    %
    % Colunas da tabela de medidas:
    %   B: Ponto de Medição (P1, P2...)              C: Data e hora (dd/mm/aaaa hh:mm)
    %   D: N° da Estação (-1 para ponto crítico)     E/F: Latitude/Longitude da Estação (ou do ponto crítico)
    %   G: Município                                 H: UF
    %   I: Tipo de Medição                           J: Faixa de Frequência
    %   K/L: Latitude/Longitude do Ponto de Medição  M: Altura da Sonda (m), obrigatória
    %   N: Tipo de Média (Espacial ou Temporal)      O: Valor Medido Médio (V/m)
    %
    % A faixa de frequência é inferida do modelo do medidor (model.ManualMeasurementFile.getSensorBand).

    properties (Constant)
        %-----------------------------------------------------------------%
        TEMPLATE_FILE    = 'Tabela de Resultados de Medição da Exposição Humana a CEMRF (v.2).xlsx'
        SHEET_NAMES      = ["Tabela de Medições", "Anexo I - Croqui"]
        FIRST_DATA_ROW   = 9
        TEMPLATE_ROWS    = 13
        MEASUREMENT_TYPE = 'Fixa'
    end


    methods (Static = true)
        %-----------------------------------------------------------------%
        function templateFullPath = templateFile(rootFolder)
            % Planilha modelo que acompanha o app (pasta "resources").
            fileName = model.ManualMeasurementFile.TEMPLATE_FILE;
            templateFullPath = fullfile(rootFolder, 'resources', fileName);

            if ~isfile(templateFullPath)
                error('model:ManualMeasurementFile:TemplateNotFound', 'Planilha modelo "%s" não encontrada.', fileName)
            end
        end

        %-----------------------------------------------------------------%
        function bandText = getSensorBand(modelName)
            % Faixa de frequência por modelo (comparação sem espaços, hífens 
            % e distinção de maiúsculas; p.ex. "AMB 8059-00" -> "amb805900"). 
            % Também aceita o texto "Marca / Modelo".
            normalizedModel = lower(regexprep(char(modelName), '[\s\-]', ''));

            if     contains(normalizedModel, 'nbm520')
                bandText = '100 kHz a 6 GHz';
            elseif contains(normalizedModel, {'amb8059', 'smp3', 'monitem'})
                bandText = '100 kHz a 8 GHz';
            else
                bandText = '(Não informada)';
            end
        end

        %-----------------------------------------------------------------%
        function write(manualTable, stationTable, projectData, context, outputFile, templateFullPath, croquiFile)
            % "manualTable" possui o formato de model.ProjectBase.initializeCustomTable('MANUALMEASUREMENT'),
            % devendo conter as medidas de um único sensor, de um ou mais locais 
            % (estações ou pontos críticos, identificados por "ID"). 
            % Os demais dados dos locais (obtidos das bases de referência) são 
            % fornecidos por "stationTable", com uma linha por local e as colunas 
            % "ID", "Latitude", "Longitude", "Municipality", "UF" e "Service". 
            % Atividade de inspeção, processo SEI e UD são obtidos de "projectData" 
            % no contexto "context". O cabeçalho é escrito nas duas abas ("Tabela 
            % de Medições" e "Anexo I - Croqui"); se informado, "croquiFile" 
            % (imagem) é inserida na área do croqui da segunda aba.
            arguments
                manualTable
                stationTable table
                projectData
                context
                outputFile
                templateFullPath
                croquiFile char = ''
            end

            firstRow  = model.ManualMeasurementFile.FIRST_DATA_ROW;
            numRows   = height(manualTable);

            if numRows == 0
                error('model:ManualMeasurementFile:EmptyTable', ...
                    'Não há medidas a serem exportadas.')
            end

            [status, msg] = copyfile(templateFullPath, outputFile, 'f');
            if ~status
                error('model:ManualMeasurementFile:CopyFailed', '%s', msg)
            end

            fileattrib(outputFile, '+w');

            hExcel = actxserver('Excel.Application');
            hExcel.Visible = false;
            hExcel.DisplayAlerts = false;

            try
                workbook = hExcel.Workbooks.Open(outputFile);
                worksheet = workbook.Worksheets.Item(1);
                
                % ## ABA 1 "Tabela de Medições" ##
                % Insere linhas adicionais, se necessário.
                if numRows > model.ManualMeasurementFile.TEMPLATE_ROWS
                    insertCount = numRows - model.ManualMeasurementFile.TEMPLATE_ROWS;
                    insertRow = firstRow + model.ManualMeasurementFile.TEMPLATE_ROWS - 1;

                    worksheet.Rows(sprintf('%d:%d', ...
                        insertRow + 1, insertRow + insertCount)).Insert();
                end

                % Cabeçalho (o valor é registrado na própria célula do rótulo).
                info = manualTable(1, :);

                [~, stationRows] = ismember(manualTable.ID, stationTable.ID);
                if any(stationRows == 0)
                    error('model:ManualMeasurementFile:StationNotFound', 'Dados não fornecidos para o(s) local(is): %s.', strjoin(unique(manualTable.ID(stationRows == 0))', ', '))
                end

                serviceList = unique(stationTable.Service(stationRows));
                serviceList = serviceList(~cellfun(@isempty, serviceList));

                issue = projectData.modules.(context).ui.issue;
                issueText = '';
                if isnumeric(issue) && isscalar(issue) && isfinite(issue) && issue > 0
                    issueText = sprintf('%.0f', issue);
                end

                % Os detalhes da atividade são obtidos do cache de "projectData" 
                % (vazio se ainda não consultados).
                seiText = '';
                try
                    issueDetails = getIssueDetailsFromCache(projectData, projectData.modules.(context).ui.system, issue);
                    seiText = issueDetails.issueContext.acao.sei.processo;
                catch
                end

                unitText = projectData.modules.(context).ui.unit;

                % O título é mantido com a formatação padrão da célula e o valor
                % (subtítulo, após a quebra de linha) recebe negrito e tamanho 11. 
                % O título deve terminar em ":" para que "read" extraia o valor.
                % O mesmo cabeçalho (e posições) é escrito na aba 2. Pontos críticos 
                % ("Station" <= 0) têm nº de estação igual a -1.
                stationList = unique(double(manualTable.Station));
                stationList = stationList(stationList > 0);

                header = {
                    'B3', 'ATIVIDADE DE INSPEÇÃO:', issueText
                    'D3', 'SEI:', seiText
                    'F3', 'UD:', unitText
                    'B4', 'ESTAÇÃO:', strjoin(string(stationList), ', ')
                    'B5', 'SERVIÇO:', strjoin(upper(serviceList), ', ')
                    'B6', 'MEDIDOR UTILIZADO:',  sprintf('%s (SIADS: %s)', info.Sensor{1}, info.SIADS{1})
                };

                croquiWorksheet = workbook.Worksheets.Item(2);
                writeHeader(worksheet, header)
                writeHeader(croquiWorksheet, header)
                % Medidas. As colunas C e E são evitadas por pertencerem a células
                % mescladas (B:C e D:E).
                bandText = model.ManualMeasurementFile.getSensorBand(info.Sensor{1});

                if strcmp(bandText, '(Não informada)')
                    bandText = '';
                end

                % Dados de cada local (coordenadas ausentes ficam vazias). O nº da 
                % estação é -1 no caso de ponto crítico.
                stationNumber    = num2cell(double(manualTable.Station));
                stationNumber(double(manualTable.Station) <= 0) = {-1};
                stationLatitude  = num2cell(stationTable.Latitude(stationRows));
                stationLongitude = num2cell(stationTable.Longitude(stationRows));
                stationLatitude(cellfun(@isnan, stationLatitude))   = {[]};
                stationLongitude(cellfun(@isnan, stationLongitude)) = {[]};

                block = [ ...
                    cellstr(compose('P%d', (1:numRows)')), ...
                    cellstr(string(manualTable.Timestamp, 'dd/MM/yyyy HH:mm')), ...
                    stationNumber, ...
                    stationLatitude, ...
                    stationLongitude, ...
                    cellstr(stationTable.Municipality(stationRows)), ...
                    cellstr(stationTable.UF(stationRows)), ...
                    repmat({model.ManualMeasurementFile.MEASUREMENT_TYPE}, numRows, 1), ...
                    repmat({bandText}, numRows, 1), ...
                    num2cell(manualTable.Latitude), ...
                    num2cell(manualTable.Longitude), ...
                    num2cell(manualTable.Height), ...
                    manualTable.AverageType, ...
                    num2cell(manualTable.FieldValue) ...
                ];

                % Escrita em bloco, preservando a formatação existente.
                lastColumn = char('B' + size(block, 2) - 1);
                lastRow = firstRow + numRows - 1;
                rangeAddress = sprintf('B%d:%s%d', firstRow, lastColumn, lastRow);
                worksheet.Range(rangeAddress).Value = block;

                % ## ABA 2 "Anexo I - Croqui" ##
                % A imagem é ajustada (sem distorção) e centralizada na área 
                % mesclada do croqui, que se inicia em B8.
                if ~isempty(croquiFile)
                    if ~isfile(croquiFile)
                        error('model:ManualMeasurementFile:CroquiNotFound', 'Imagem do croqui "%s" não encontrada.', croquiFile)
                    end

                    area  = croquiWorksheet.Range('B8').MergeArea;
                    shape = croquiWorksheet.Shapes.AddPicture(croquiFile, 0, -1, area.Left, area.Top, -1, -1);
                    shape.LockAspectRatio = -1;
                    shape.Width = shape.Width * min(area.Width/shape.Width, area.Height/shape.Height);
                    shape.Left  = area.Left + (area.Width  - shape.Width)  / 2;
                    shape.Top   = area.Top  + (area.Height - shape.Height) / 2;
                end

                % Salva e fecha.
                workbook.Save();
                workbook.Close(false);

            catch ME
                % Garante o fechamento dos objetos COM em caso de erro.
                try
                    workbook.Close(false);
                catch
                end

                hExcel.Quit();
                delete(hExcel);

                rethrow(ME)
            end

            hExcel.Quit();
            delete(hExcel);
        end


        %-----------------------------------------------------------------%
        function data = read(fileName)
            % Sem "Range", readcell desconsidera linhas e colunas vazias iniciais, 
            % razão pela qual as posições não são presumidas: as informações são 
            % localizadas pelos títulos (rótulos "XXX:" e cabeçalho da tabela).
            % A planilha pode conter mais de um local (estação ou ponto crítico): 
            % "data.Measurements" possui as colunas "ID", "Type" e "Station" e 
            % "data.Stations" os dados de cada local. Linhas com nº de estação -1 (ou vazio) são 
            % pontos críticos ("Station" igual a -1), cujas coordenadas são as 
            % informadas nas colunas de latitude/longitude da estação.
            raw = readcell(fileName, 'Sheet', 1);

            headerRow = findHeaderRow(raw);
            if isempty(headerRow)
                error('model:ManualMeasurementFile:InvalidFormat', 'Não foi localizado o cabeçalho da tabela de medidas ("Ponto de Medição").')
            end

            columns = struct( ...
                'Point',            findColumn(raw, headerRow, '^Ponto de Medi'), ...
                'Timestamp',        findColumn(raw, headerRow, '^Data e Hora'), ...
                'Station',          findColumn(raw, headerRow, '^N.{1,2} da Esta..o'), ...
                'StationLatitude',  findColumn(raw, headerRow, '^Latitude da Esta..o'), ...
                'StationLongitude', findColumn(raw, headerRow, '^Longitude da Esta..o'), ...
                'Municipality',     findColumn(raw, headerRow, '^Munic.pio'), ...
                'UF',               findColumn(raw, headerRow, '^UF$'), ...
                'Latitude',         findColumn(raw, headerRow, '^Latitude do Ponto'), ...
                'Longitude',        findColumn(raw, headerRow, '^Longitude do Ponto'), ...
                'Height',           findColumn(raw, headerRow, '^Altura'), ...
                'AverageType',      findColumn(raw, headerRow, '^Tipo de M.dia'), ...
                'FieldValue',       findColumn(raw, headerRow, '^Valor Medido M.dio') ...
            );

            requiredColumns = {'Timestamp', 'Station', 'Latitude', 'Longitude', 'Height', 'AverageType', 'FieldValue'};
            missingColumns  = requiredColumns(cellfun(@(x) columns.(x) == 0, requiredColumns));
            if ~isempty(missingColumns)
                error('model:ManualMeasurementFile:InvalidFormat', 'Colunas não localizadas no cabeçalho da tabela: %s.', strjoin(missingColumns, ', '))
            end

            % "MEDIDOR UTILIZADO:<quebra de linha>Marca / Modelo (SIADS: 123)"
            sensorText = findLabeledText(raw, headerRow, 'MEDIDOR UTILIZADO');
            medidor = regexp(sensorText, '^(?<Sensor>.*?)\s*\(SIADS:\s*(?<SIADS>[^)]*?)\s*\)', 'names', 'once');
            if isempty(medidor)
                medidor = struct('Sensor', sensorText, 'SIADS', '');
            end

            data = struct( ...
                'Service', findLabeledText(raw, headerRow, 'SERVI.O'),     ...
                'Sensor',  medidor.Sensor,                                 ...
                'SIADS',   medidor.SIADS                                   ...
            );

            timestamps = NaT(0, 1);
            stationIds = zeros(0, 1);
            stationLatitudes  = zeros(0, 1);
            stationLongitudes = zeros(0, 1);
            municipalities    = {};
            ufs        = {};
            latitudes  = zeros(0, 1);
            longitudes = zeros(0, 1);
            heights    = zeros(0, 1);
            averageType = {};
            fieldValue = zeros(0, 1);
            invalidRows = [];
            invalidStationRows = [];
            invalidHeightRows  = [];
            invalidAverageRows = [];
            averageTypeItems   = {'Espacial', 'Temporal'};
            for rowIdx = headerRow+1:size(raw, 1)
                if startsWith(cellText(raw, rowIdx, columns.Point), 'Observa')
                    break
                end

                latitude  = cellNumber(raw, rowIdx, columns.Latitude);
                longitude = cellNumber(raw, rowIdx, columns.Longitude);
                value     = cellNumber(raw, rowIdx, columns.FieldValue);
                if any(isnan([latitude, longitude, value]))
                    continue
                end

                timestamp = cellDatetime(raw, rowIdx, columns.Timestamp);
                if isnat(timestamp)
                    invalidRows(end+1) = rowIdx;
                    continue
                end

                % Com nº de estação igual a -1 (ou vazio), a linha refere-se a um ponto crítico, que 
                % é identificado pelas coordenadas informadas nas colunas da estação.
                stationId        = cellNumber(raw, rowIdx, columns.Station);
                stationLatitude  = cellNumber(raw, rowIdx, columns.StationLatitude);
                stationLongitude = cellNumber(raw, rowIdx, columns.StationLongitude);
                if isnan(stationId) || (stationId <= 0)
                    if any(isnan([stationLatitude, stationLongitude]))
                        invalidStationRows(end+1) = rowIdx;
                        continue
                    end
                    stationId = -1;
                end

                % A altura da sonda é obrigatória (valor numérico não negativo).
                probeHeight = cellNumber(raw, rowIdx, columns.Height);
                if isnan(probeHeight) || (probeHeight < 0)
                    invalidHeightRows(end+1) = rowIdx;
                    continue
                end

                [isValidType, typeIdx] = ismember(lower(cellText(raw, rowIdx, columns.AverageType)), lower(averageTypeItems));
                if ~isValidType
                    invalidAverageRows(end+1) = rowIdx;
                    continue
                end

                stationIds(end+1, 1)        = stationId;
                stationLatitudes(end+1, 1)  = stationLatitude;
                stationLongitudes(end+1, 1) = stationLongitude;
                municipalities{end+1, 1}    = cellText(raw, rowIdx, columns.Municipality);
                ufs{end+1, 1}               = cellText(raw, rowIdx, columns.UF);

                timestamps(end+1, 1) = timestamp;
                latitudes(end+1, 1)  = latitude;
                longitudes(end+1, 1) = longitude;
                heights(end+1, 1)    = probeHeight;
                averageType{end+1, 1} = averageTypeItems{typeIdx};
                fieldValue(end+1, 1) = value;
            end

            if ~isempty(invalidRows)
                error('model:ManualMeasurementFile:InvalidTimestamp', 'Data e hora inválida (esperado dd/mm/aaaa hh:mm) na(s) linha(s): %s.', strjoin(string(invalidRows), ', '))
            end

            if ~isempty(invalidStationRows)
                error('model:ManualMeasurementFile:InvalidStation', 'N° da estação inválido na(s) linha(s): %s. Para ponto crítico (nº de estação -1), informe a latitude e a longitude.', strjoin(string(invalidStationRows), ', '))
            end

            if ~isempty(invalidHeightRows)
                error('model:ManualMeasurementFile:InvalidHeight', 'Altura da sonda inválida (obrigatória, em metros) na(s) linha(s): %s.', strjoin(string(invalidHeightRows), ', '))
            end

            if ~isempty(invalidAverageRows)
                error('model:ManualMeasurementFile:InvalidAverageType', 'Tipo de média inválido (esperado "Espacial" ou "Temporal") na(s) linha(s): %s.', strjoin(string(invalidAverageRows), ', '))
            end

            if isempty(timestamps)
                error('model:ManualMeasurementFile:NoMeasurements', 'Não foram identificadas medidas na planilha.')
            end

            % "ID" e "Type" conforme model.ProjectBase.manualMeasurementID, a partir das 
            % coordenadas da planilha. Cabe ao chamador relacioná-los aos locais do projeto.
            numRows = numel(stationIds);
            idList  = cell(numRows, 1);
            typeList = cell(numRows, 1);
            for ii = 1:numRows
                [idList{ii}, typeList{ii}] = model.ProjectBase.manualMeasurementID(stationIds(ii), stationLatitudes(ii), stationLongitudes(ii));
            end

            % Uma linha por local (dados da primeira ocorrência na planilha).
            [~, firstIdxs] = unique(idList, 'stable');
            data.Stations = table( ...
                idList(firstIdxs), typeList(firstIdxs), int32(stationIds(firstIdxs)), stationLatitudes(firstIdxs), stationLongitudes(firstIdxs), municipalities(firstIdxs), ufs(firstIdxs), ...
                'VariableNames', {'ID', 'Type', 'Station', 'Latitude', 'Longitude', 'Municipality', 'UF'} ...
            );

            timestamps.Format = 'dd/MM/yyyy HH:mm:ss';
            data.Measurements = table( ...
                idList, typeList, int32(stationIds), timestamps, latitudes, longitudes, heights, averageType, fieldValue, ...
                'VariableNames', {'ID', 'Type', 'Station', 'Timestamp', 'Latitude', 'Longitude', 'Height', 'AverageType', 'FieldValue'} ...
            );
        end
    end


    methods (Static = true, Access = private)
        %-----------------------------------------------------------------%
        function insertRows(outputFile, sheetName, templateRow, numRows)
            % As linhas inseridas replicam o formato (inclusive células mescladas)
            % da última linha de medidas do modelo.
            if ~ispc
                error('model:ManualMeasurementFile:ExcelRequired', 'A exportação de mais de %d medidas por planilha demanda o Excel (Windows).', model.ManualMeasurementFile.TEMPLATE_ROWS)
            end

            hExcel = actxserver('Excel.Application');
            cleanupObj = onCleanup(@() quitExcel(hExcel));
            hExcel.DisplayAlerts = false;

            hWorkbook = invoke(hExcel.Workbooks, 'Open', outputFile);
            hSheet    = hWorkbook.Sheets.Item(sheetName);

            invoke(hSheet.Rows.Item(templateRow), 'Copy');
            invoke(hSheet.Range(sprintf('%d:%d', templateRow+1, templateRow+numRows)), 'Insert');
            hExcel.CutCopyMode = 0;

            invoke(hWorkbook, 'Save');
            invoke(hWorkbook, 'Close', false);
        end
    end
end


%-------------------------------------------------------------------------%
function writeHeader(worksheet, header)
    for k = 1:size(header, 1)
        cellRange = worksheet.Range(header{k, 1});
        title     = header{k, 2};
        subtitle  = char(header{k, 3});

        cellRange.Value = [title newline subtitle];

        if ~isempty(subtitle)
            subtitleChars = get(cellRange, 'Characters', numel(title) + 2, numel(subtitle));
            subtitleChars.Font.Bold = true;
            subtitleChars.Font.Size = 11;
        end
    end
end

%-------------------------------------------------------------------------%
function quitExcel(hExcel)
    try
        invoke(hExcel, 'Quit');
        delete(hExcel)
    catch
    end
end


%-------------------------------------------------------------------------%
function text = afterColon(text)
    text = strtrim(regexprep(text, '^[^:]*:\s*', ''));
end

%-------------------------------------------------------------------------%
function rowIdx = findHeaderRow(raw)
    % Primeira linha cuja primeira célula preenchida é "Ponto de Medição...".
    rowIdx = [];
    for ii = 1:size(raw, 1)
        if any(cellfun(@(x) ~isempty(regexpi(x, '^Ponto de Medi', 'once')), cellTexts(raw(ii, :))))
            rowIdx = ii;
            return
        end
    end
end

%-------------------------------------------------------------------------%
function colIdx = findColumn(raw, headerRow, pattern)
    % Índice da coluna cujo título (linha "headerRow") satisfaz "pattern" 
    % (0 se ausente).
    titles = cellTexts(raw(headerRow, :));
    colIdx = find(cellfun(@(x) ~isempty(regexpi(x, pattern, 'once')), titles), 1);
    if isempty(colIdx)
        colIdx = 0;
    end
end

%-------------------------------------------------------------------------%
function text = findLabeledText(raw, headerRow, labelPattern)
    % Valor de células "RÓTULO:<quebra de linha>valor" localizadas acima do 
    % cabeçalho da tabela (vazio se ausente).
    text = '';
    for ii = 1:headerRow-1
        rowTexts = cellTexts(raw(ii, :));
        colIdx   = find(cellfun(@(x) ~isempty(regexpi(x, ['^' labelPattern '\s*:'], 'once')), rowTexts), 1);
        if ~isempty(colIdx)
            text = afterColon(rowTexts{colIdx});
            return
        end
    end
end

%-------------------------------------------------------------------------%
function texts = cellTexts(rawRow)
    texts = arrayfun(@(ii) cellText(rawRow, 1, ii), 1:numel(rawRow), 'UniformOutput', false);
end

%-------------------------------------------------------------------------%
function text = cellText(raw, rowIdx, colIdx)
    text = '';
    if rowIdx > size(raw, 1) || colIdx < 1 || colIdx > size(raw, 2)
        return
    end

    value = raw{rowIdx, colIdx};
    if ischar(value) || isstring(value)
        text = strtrim(char(value));
    elseif isnumeric(value) && isscalar(value) && ~isnan(value)
        text = num2str(value);
    elseif isdatetime(value) && ~isnat(value)
        text = char(value);
    end
end

%-------------------------------------------------------------------------%
function value = cellNumber(raw, rowIdx, colIdx)
    value = NaN;
    if rowIdx > size(raw, 1) || colIdx < 1 || colIdx > size(raw, 2)
        return
    end

    content = raw{rowIdx, colIdx};
    if isnumeric(content) && isscalar(content)
        value = double(content);
    elseif ischar(content) || isstring(content)
        value = str2double(replace(strtrim(char(content)), ',', '.'));
    end
end

%-------------------------------------------------------------------------%
function timestamp = cellDatetime(raw, rowIdx, colIdx)
    timestamp = NaT;
    if rowIdx > size(raw, 1) || colIdx < 1 || colIdx > size(raw, 2)
        return
    end

    content = raw{rowIdx, colIdx};
    if isdatetime(content)
        timestamp = content;
    elseif isnumeric(content) && isscalar(content) && ~isnan(content)
        timestamp = datetime(content, 'ConvertFrom', 'excel');
    elseif ischar(content) || isstring(content)
        for inputFormat = {'dd/MM/yyyy HH:mm:ss', 'dd/MM/yyyy HH:mm', 'dd/MM/yyyy'}
            try
                timestamp = datetime(strtrim(char(content)), 'InputFormat', inputFormat{1});
                break
            catch
            end
        end
    end
end
