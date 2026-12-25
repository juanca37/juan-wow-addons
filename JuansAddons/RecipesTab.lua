-- Recipes tab: every material with the recipes you know, and a check on each one.

local JA = JuansAddons

local ROW_HEIGHT = 24
local MANY = 6 -- materials with more recipes than this start collapsed

local toggled = {} -- [material] = true if you clicked it to change how it starts

local function IsExpanded(material, options)
    return (#options <= MANY) ~= (toggled[material] or false)
end

-- The full list of reagents, for the recipes that do not fit on their line.
local function ShowReagents(row)
    if not row.option or #row.option.others == 0 then return end
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:AddLine(JA.ItemName(row.result))
    for itemID, count in pairs(JA.Recipe(row.result).reagents) do
        GameTooltip:AddLine(("%d %s"):format(count, JA.ItemName(itemID)), 1, 1, 1)
    end
    GameTooltip:Show()
end

local function CreateRow(parent)
    local row = CreateFrame("Button", nil, parent)
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(20, 20)
    row.icon:SetPoint("LEFT", 14, 0)
    row.sign = JA.CreateText(row, "GameFontNormal", 0)
    row.name = JA.CreateText(row, "GameFontNormal", 40, nil, 300)
    row.check = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
    row.check:SetSize(24, 24)
    row.check:SetPoint("LEFT", 36, 0)
    row.recipe = JA.CreateText(row, "GameFontHighlight", 66, nil, 330)
    row.recipe:SetWordWrap(false)
    row.value = JA.CreateText(row, "GameFontHighlightSmall", 400, nil, 160)

    -- Clicking a recipe anywhere on its line works too.
    local function OnClick()
        if row.result then
            JA.SetRecipeEnabled(row.result, not JA.IsRecipeEnabled(row.result))
        else
            toggled[row.material] = not toggled[row.material] or nil
        end
        JA.RefreshTab("recipes")
    end
    row:SetScript("OnClick", OnClick)
    row:SetScript("OnEnter", ShowReagents)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row.check:SetScript("OnClick", OnClick)
    return row
end

local function FillMaterial(row, line)
    row.icon:SetTexture(C_Item.GetItemIconByID(line.material))
    row.sign:SetText(line.expanded and "-" or "+")
    row.name:SetText(JA.ItemName(line.material))
    row.value:SetText(line.raw and "en bruto: " .. JA.FormatMoney(line.raw) or "")
end

local function FillRecipe(row, line)
    local option = line.option
    row.check:SetChecked(option.enabled)
    local text = JA.ItemName(option.result)
    if option.makes ~= 1 or option.uses ~= 1 then
        text = ("%s (%g por %g)"):format(text, option.makes, option.uses)
    end
    if #option.others > 0 then text = text .. ", con " .. JA.OthersText(option) end
    row.recipe:SetText(option.enabled and text or "|cff909090" .. text .. "|r")
    local value = ""
    if option.value then
        local color = option.value >= (line.raw or 0) and "|cff40ff40" or "|cffff8040"
        value = color .. JA.FormatMoney(option.value) .. "|r"
        if line.best then value = value .. "  < cuenta esta" end
    end
    row.value:SetText(value)
end

local function FillRow(row, line)
    row.material, row.result, row.option = line.material, line.option and line.option.result, line.option
    local isRecipe = line.option ~= nil
    row.icon:SetShown(not isRecipe)
    row.sign:SetShown(not isRecipe)
    row.name:SetShown(not isRecipe)
    row.check:SetShown(isRecipe)
    row.recipe:SetShown(isRecipe)
    if isRecipe then FillRecipe(row, line) else FillMaterial(row, line) end
end

local function Create(frame)
    local help = JA.CreateText(frame, "GameFontHighlightSmall", 0, 0, JA.CONTENT_WIDTH)
    help:SetText("Marca lo que fabricas con cada material. Si marcas varias recetas cuenta la que más da; "
        .. "si no marcas ninguna, cuenta en bruto. La cifra es lo que saca cada unidad, restando los demás materiales.\n"
        .. "Abre la ventana de una profesión para que aparezcan aquí las recetas que te sabes.")
    help:SetSpacing(2)
    frame.list = JA.CreateList(frame, ROW_HEIGHT, CreateRow, FillRow)
    frame.list.scroll:SetPoint("TOPLEFT", 0, -50)
    frame.list.scroll:SetPoint("BOTTOMRIGHT", -24, 0)
end

local function Render(frame)
    local materials = JA.Materials()
    table.sort(materials, function(a, b)
        local x, y = JA.ItemName(a), JA.ItemName(b)
        if x ~= y then return x < y end
        return a < b
    end)
    local lines = {}
    for _, material in ipairs(materials) do
        local options = JA.Options(material)
        local raw = JA.UnitValue(material)
        local expanded = IsExpanded(material, options)
        lines[#lines + 1] = { material = material, raw = raw, expanded = expanded }
        local enabled = 0
        for _, option in ipairs(options) do
            if option.enabled then enabled = enabled + 1 end
        end
        local best = JA.Conversion(material)
        for _, option in ipairs(expanded and options or {}) do
            lines[#lines + 1] = { material = material, option = option, raw = raw,
                best = enabled > 1 and option.result == best.result }
        end
    end
    frame.list:SetLines(lines)
end

JA.AddTab("recipes", "Recetas", 1, Create, function(frame)
    JA.Cached(function() Render(frame) end)
end)
