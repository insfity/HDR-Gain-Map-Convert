local LrDialogs = import 'LrDialogs'
local LrFileUtils = import 'LrFileUtils'
local LrPathUtils = import 'LrPathUtils'
local LrTasks = import 'LrTasks'
local LrView = import 'LrView'

local provider = {
    hideSections = { 'exportLocation', 'fileNaming', 'fileSettings', 'video', 'postProcessing' },
    canExportVideo = false,
    exportPresetFields = {
        { key = 'outputFolder', default = '' },
        { key = 'imageQuality', default = 95 },
        { key = 'highlightAdjustment', default = 0 },
    },
}

local function validFolder(path)
    return type(path) == 'string' and path ~= '' and LrPathUtils.isAbsolute(path)
        and LrFileUtils.exists(path) == 'directory'
end

function provider.startDialog(properties)
    local function validate()
        if validFolder(properties.outputFolder) then
            properties.LR_cantExportBecause = nil
        else
            properties.LR_cantExportBecause = '请选择一个有效的导出文件夹。'
        end
    end
    properties:addObserver('outputFolder', validate)
    validate()
end

function provider.sectionsForTopOfDialog(f, properties)
    local function chooseFolder()
        local result = LrDialogs.runOpenPanel {
            title = '选择 HEIC 导出文件夹',
            prompt = '选取',
            canChooseFiles = false,
            canChooseDirectories = true,
            canCreateDirectories = true,
            allowsMultipleSelection = false,
            initialDirectory = validFolder(properties.outputFolder) and properties.outputFolder or nil,
        }
        if result then
            properties.outputFolder = result[1]
        end
    end

    local function slider(label, key, min, max)
        return f:row {
            f:static_text { title = label, width = LrView.share 'gainMapLabel' },
            f:slider {
                value = LrView.bind(key),
                min = min,
                max = max,
                integral = true,
                fill_horizontal = 1,
            },
            f:edit_field {
                value = LrView.bind(key),
                min = min,
                max = max,
                precision = 0,
                width_in_chars = 5,
            },
        }
    end

    return {
        {
            title = 'HDR Gain Map HEIC',
            bind_to_object = properties,
            f:row {
                f:static_text { title = '导出位置', width = LrView.share 'gainMapLabel' },
                f:edit_field { value = LrView.bind 'outputFolder', width_in_chars = 32, fill_horizontal = 1 },
                f:push_button { title = '选取…', action = chooseFolder },
            },
            slider('图像质量', 'imageQuality', 1, 100),
            slider('HDR 高光微调', 'highlightAdjustment', -100, 100),
            f:static_text { title = '高光设为 0 时保留原始 HDR。微调只影响 HDR，SDR 底图保持不变。' },
            f:static_text { title = '10 位 HEIC · HDR · Display P3。请先在「修改照片」模块开启 HDR。' },
        },
    }
end

function provider.updateExportSettings(settings)
    -- Lightroom renders its current edits to an internal temporary folder.
    settings.LR_export_destinationType = 'tempFolder'
    settings.LR_export_useSubfolder = false
    settings.LR_reimportExportedPhoto = false
    settings.LR_format = 'PNG'
    settings.LR_enableHDRDisplay = true
    settings.LR_export_colorSpace = 'P3_hdr'
    settings.LR_export_bitDepth = 16
    settings.LR_export_bitDepthPNGJXL = 16
end

local function shellQuote(path)
    return "'" .. path:gsub("'", "'\\''") .. "'"
end

local function availableOutputPath(folder, filename)
    local stem = LrPathUtils.removeExtension(LrPathUtils.leafName(filename))
    local output = LrPathUtils.child(folder, stem .. '.HEIC')
    local suffix = 2
    while LrFileUtils.exists(output) do
        output = LrPathUtils.child(folder, string.format('%s-%d.HEIC', stem, suffix))
        suffix = suffix + 1
    end
    return output
end

local function convert(helper, input, output, quality, highlight)
    local logPath = input .. '.hdr-gain-map.log'
    local command = string.format('%s %s %s %d %d > %s 2>&1',
        shellQuote(helper), shellQuote(input), shellQuote(output),
        quality, highlight, shellQuote(logPath))
    local status = LrTasks.execute(command)
    if status == 0 then
        return nil
    end
    local message = 'HEIC 转换失败（退出代码 ' .. tostring(status) .. '）。'
    local log = io.open(logPath, 'r')
    if log then
        local detail = log:read(4096)
        log:close()
        if detail then
            message = message .. '\n' .. detail
        end
    end
    return message
end

function provider.processRenderedPhotos(_, exportContext)
    local settings = exportContext.propertyTable
    local session = exportContext.exportSession
    local progress = exportContext:configureProgress { title = '正在导出 HDR HEIC' }
    local total = session:countRenditions()
    local helper = LrPathUtils.child(_PLUGIN.path, 'hdr-gain-map-export')
    local quality = math.floor(math.max(1, math.min(100, tonumber(settings.imageQuality) or 95)) + 0.5)
    local highlight = math.floor(math.max(-100, math.min(100, tonumber(settings.highlightAdjustment) or 0)) + 0.5)

    for i, rendition in session:renditions {
        stopIfCanceled = true,
        progressScope = progress,
        renderProgressPortion = 0,
    } do
        if not rendition.wasSkipped then
            local rendered, pathOrError = rendition:waitForRender()
            if progress:isCanceled() then
                break
            end
            local message
            if not rendered then
                message = 'Lightroom 渲染失败。\n' .. tostring(pathOrError)
            elseif not validFolder(settings.outputFolder) then
                message = '导出文件夹无法访问。'
            else
                local filename = rendition.photo:getFormattedMetadata('fileName') or pathOrError
                local output = availableOutputPath(settings.outputFolder, filename)
                message = convert(helper, pathOrError, output, quality, highlight)
            end
            if message then
                rendition:uploadFailed(message)
            end
        end
        progress:setPortionComplete(i, total)
    end
end

return provider
