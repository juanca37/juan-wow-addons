-- Recipes tab: what you craft with each material.

local JA = JuansAddons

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

local function CreateRow(parent)
    local row = CreateFrame("Frame", nil, parent)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(22, 22)
    row.icon:SetPoint("LEFT")
    row.name = JA.CreateText(row, "GameFontHighlight", 30, nil, 160)
    row.button = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    row.button:SetSize(210, 22)
    row.button:SetPoint("LEFT", 194, 0)
    row.button:SetScript("OnClick", function()
        JA.ChooseResult(row.material, NextOption(row.material))
        JA.RefreshTab("recipes")
    end)
    row.value = JA.CreateText(row, "GameFontHighlightSmall", 412)
    return row
end

local function FillRow(row, material)
    row.material = material
    local conversion = JA.Conversion(material)
    row.icon:SetTexture(C_Item.GetItemIconByID(material))
    row.name:SetText(JA.ItemName(material))
    if conversion then
        row.button:SetText(("%s (%d por %d)"):format(JA.ItemName(conversion.result), conversion.makes, conversion.uses))
    else
        row.button:SetText("Vender en bruto")
    end
    row.value:SetText(CompareValues(material, conversion))
end

local function Create(frame)
    local help = JA.CreateText(frame, "GameFontHighlightSmall", 0, 0, JA.CONTENT_WIDTH)
    help:SetText("El valor de la bolsa cuenta cada material como lo que haces con él. Pulsa el botón para cambiarlo. "
        .. "Abre la ventana de una profesión para que aparezcan aquí tus recetas de un solo material.")
    frame.list = JA.CreateList(frame, 30, CreateRow, FillRow)
    frame.list.scroll:SetPoint("TOPLEFT", 0, -34)
    frame.list.scroll:SetPoint("BOTTOMRIGHT", -24, 0)
end

local function Render(frame)
    local materials = JA.Materials()
    table.sort(materials, function(a, b)
        local x, y = JA.ItemName(a), JA.ItemName(b)
        if x ~= y then return x < y end
        return a < b
    end)
    frame.list:SetLines(materials)
end

JA.AddTab("recipes", "Recetas", 1, Create, Render)
