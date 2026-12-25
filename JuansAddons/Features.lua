-- Turning features on and off from the Settings tab, without reloading the game.
-- JuansAddonsDB.disabled = { [addon] = true }

local JA = JuansAddons

local FEATURES = {
    { "MejorValorBolsa", "Cuánto vale la bolsa, y la aventura" },
    { "MenosValor", "Botón para marcar lo que menos vale" },
    { "MoverTodo", "Mayús + clic derecho mueve todos los montones" },
    { "CorreoConHueco", "Abrir todo el correo deja un hueco libre" },
    { "CalculadoraCompra", "Panel de ganancia en la subasta" },
    { "DondeVender", "Marcas y precios en la pestaña Venta" },
    { "HistorialMateriales", "Historial de compras y ventas. Apagado no apunta nada" },
}

local listeners = {} -- { [addon] = function }

function JA.IsFeatureEnabled(addon)
    local disabled = JuansAddonsDB and JuansAddonsDB.disabled
    return not (disabled and disabled[addon])
end

-- Calls `func` when the addon is turned on or off.
function JA.OnFeatureToggled(addon, func)
    listeners[addon] = func
end

function JA.SetFeatureEnabled(addon, enabled)
    JuansAddonsDB = JuansAddonsDB or {}
    JuansAddonsDB.disabled = JuansAddonsDB.disabled or {}
    JuansAddonsDB.disabled[addon] = not enabled or nil
    if listeners[addon] then listeners[addon]() end
end

local function CreateRow(parent)
    local row = CreateFrame("Button", nil, parent)
    row.check = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
    row.check:SetSize(26, 26)
    row.check:SetPoint("LEFT")
    row.name = JA.CreateText(row, "GameFontHighlight", 32, nil, 190)
    row.description = JA.CreateText(row, "GameFontHighlightSmall", 224, nil, 340)
    local function OnClick()
        JA.SetFeatureEnabled(row.addon, not JA.IsFeatureEnabled(row.addon))
        JA.RefreshTab("settings")
    end
    row:SetScript("OnClick", OnClick)
    row.check:SetScript("OnClick", OnClick)
    return row
end

local function FillRow(row, feature)
    row.addon = feature[1]
    row.check:SetChecked(JA.IsFeatureEnabled(row.addon))
    row.name:SetText(C_AddOns.GetAddOnMetadata(row.addon, "Title") or row.addon)
    row.description:SetText(feature[2])
end

local function Create(frame)
    local help = JA.CreateText(frame, "GameFontHighlightSmall", 0, 0, JA.CONTENT_WIDTH)
    help:SetText("Los cambios se aplican al momento y tus datos no se borran al apagar algo.")
    frame.afk = JA.CreateText(frame, "GameFontHighlight", 60, -29)
    for i, step in ipairs({ -5, 5 }) do
        local button = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
        button:SetSize(24, 22)
        button:SetPoint("TOPLEFT", (i - 1) * 26, -24)
        button:SetText(step < 0 and "-" or "+")
        button:SetScript("OnClick", function()
            JA.SetAfkMinutes(JA.AfkMinutes() + step)
            JA.RefreshTab("settings")
        end)
    end
    frame.list = JA.CreateList(frame, 30, CreateRow, FillRow)
    frame.list.scroll:SetPoint("TOPLEFT", 0, -56)
    frame.list.scroll:SetPoint("BOTTOMRIGHT", -24, 0)
end

-- The ones disabled in the game's own addon list are not shown.
local function Render(frame)
    local lines = {}
    for _, feature in ipairs(FEATURES) do
        if C_AddOns.IsAddOnLoaded(feature[1]) then lines[#lines + 1] = feature end
    end
    frame.list:SetLines(lines)
    frame.afk:SetText(("Vas a estar AFK %d minutos (para saber cuánto comprar)"):format(JA.AfkMinutes()))
end

JA.AddTab("settings", "Ajustes", 4, Create, Render)
