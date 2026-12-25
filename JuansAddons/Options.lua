-- Options panel: what you craft with each material.
-- Opened with /juan or from Options > AddOns > Juan's Addons.

local JA = JuansAddons

local ROW_HEIGHT = 30
local rows = {}
local category

local panel = CreateFrame("Frame")
panel:Hide()

local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
title:SetPoint("TOPLEFT", 16, -16)
title:SetText("Qué fabricas con cada material")

local help = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
help:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
help:SetPoint("RIGHT", panel, "RIGHT", -32, 0)
help:SetJustifyH("LEFT")
help:SetText("El valor de la bolsa cuenta cada material como lo que haces con él. Pulsa el botón para cambiarlo. "
    .. "Abre la ventana de una profesión para que aparezcan aquí tus recetas de un solo material.")

local scroll = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
scroll:SetPoint("TOPLEFT", help, "BOTTOMLEFT", 0, -12)
scroll:SetPoint("BOTTOMRIGHT", -32, 12)
local list = CreateFrame("Frame", nil, scroll)
list:SetSize(600, 1)
scroll:SetScrollChild(list)

local function ItemName(itemID)
    local name = C_Item.GetItemNameByID(itemID)
    if not name then C_Item.RequestLoadItemDataByID(itemID) end
    return name or "..."
end

-- Moves to the next option; after the last one comes "Vender en bruto" (sell raw).
local function NextOption(material)
    local results = {}
    for result in pairs(JA.OptionsFor(material)) do results[#results + 1] = result end
    table.sort(results)
    local current = JA.ChosenResult(material)
    if not current then return results[1] end
    for i, result in ipairs(results) do
        if result == current then return results[i + 1] end
    end
end

local Render

local function CreateRow(i)
    local row = CreateFrame("Frame", nil, list)
    row:SetSize(600, ROW_HEIGHT)
    row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_HEIGHT)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(22, 22)
    row.icon:SetPoint("LEFT")
    row.name = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
    row.name:SetSize(160, ROW_HEIGHT)
    row.name:SetJustifyH("LEFT")
    row.button = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    row.button:SetSize(220, 22)
    row.button:SetPoint("LEFT", row.name, "RIGHT", 4, 0)
    row.button:SetScript("OnClick", function()
        JA.ChooseResult(row.material, NextOption(row.material))
        Render()
    end)
    row.value = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    row.value:SetPoint("LEFT", row.button, "RIGHT", 8, 0)
    return row
end

-- "3s 10c > 4s", green if crafting wins and orange if it loses.
local function CompareValues(material, conversion)
    local raw = JA.UnitValue(material)
    if not raw then return "" end
    if not conversion then return JA.FormatMoney(raw) end
    local unit = JA.UnitValue(conversion.result)
    if not unit then return "" end
    local crafted = unit * conversion.makes / conversion.uses
    return ("%s > %s%s|r"):format(JA.FormatMoney(raw), crafted >= raw and "|cff40ff40" or "|cffff8040", JA.FormatMoney(crafted))
end

function Render()
    local materials = JA.Materials()
    table.sort(materials, function(a, b)
        local x, y = ItemName(a), ItemName(b)
        if x ~= y then return x < y end
        return a < b
    end)
    for i, material in ipairs(materials) do
        local row = rows[i] or CreateRow(i)
        rows[i] = row
        row.material = material
        local conversion = JA.Conversion(material)
        row.icon:SetTexture(C_Item.GetItemIconByID(material))
        row.name:SetText(ItemName(material))
        if conversion then
            row.button:SetText(("%s (%d por %d)"):format(ItemName(conversion.result), conversion.makes, conversion.uses))
        else
            row.button:SetText("Vender en bruto")
        end
        row.value:SetText(CompareValues(material, conversion))
        row:Show()
    end
    for i = #materials + 1, #rows do rows[i]:Hide() end
    list:SetHeight(math.max(#materials * ROW_HEIGHT, 1))
end

-- Names arrive gradually the first time: render once per batch.
local pending = false
panel:SetScript("OnShow", function()
    panel:RegisterEvent("GET_ITEM_INFO_RECEIVED")
    Render()
end)
panel:SetScript("OnHide", function() panel:UnregisterEvent("GET_ITEM_INFO_RECEIVED") end)
panel:SetScript("OnEvent", function()
    if pending then return end
    pending = true
    C_Timer.After(0.3, function()
        pending = false
        if panel:IsVisible() then Render() end
    end)
end)

category = Settings.RegisterCanvasLayoutCategory(panel, "Juan's Addons")
Settings.RegisterAddOnCategory(category)

function JA.OpenOptions()
    if InCombatLockdown() then
        JA.Print("las opciones no se pueden abrir en combate.")
        return
    end
    Settings.OpenToCategory(category:GetID())
end

SLASH_JUANSADDONS1 = "/juan"
SlashCmdList["JUANSADDONS"] = JA.OpenOptions
