-- Historial de Materiales: the tab. Opened with /historial or /juan.

local _, H = ...
local JA = JuansAddons

local ROW_HEIGHT = 20
local COLUMNS = { { "Día", 80 }, { "Compraste", 75 }, { "A", 85 }, { "Vendiste", 75 }, { "A", 85 }, { "Ganaste", 110 } }

-- The menu on the left: one row per material.
local MENU_WIDTH, MENU_ROW_HEIGHT = 196, 36
local LEFT = MENU_WIDTH + 34 -- where the rest of the tab starts, after the scroll bar

local tab -- frame of the tab, once created
local material
local expanded = {} -- [day] = true if its purchases and sales are shown

local function RoundText(n)
    return tostring(math.floor(n + 0.5))
end

function H.DayName(t)
    local day = H.DayKey(t)
    if day == H.DayKey(time()) then return "Hoy" end
    if day == H.DayKey(time() - 86400) then return "Ayer" end
    return date("%d/%m/%y", t)
end

local function BuildLines(days)
    local lines = {}
    for _, d in ipairs(days) do
        local t = d.purchases[1] and d.purchases[1].t or d.sales[1].t
        local hasPurchases, hasSales = d.bought > 0, d.sold > 0
        lines[#lines + 1] = { day = d.key, cells = {
            (expanded[d.key] and "- " or "+ ") .. H.DayName(t),
            hasPurchases and RoundText(d.bought) or "",
            hasPurchases and JA.FormatMoney(d.spent / d.bought) or "",
            hasSales and RoundText(d.sold) or "",
            hasSales and JA.FormatMoney(d.income / d.sold) or "",
            hasSales and JA.SignedMoney(d.income - d.cost) or "",
        } }
        if expanded[d.key] then
            for _, purchase in ipairs(d.purchases) do
                lines[#lines + 1] = { text = ("%s  Compraste %s a %s (%s)"):format(date("%H:%M", purchase.t),
                    RoundText(purchase.n), JA.FormatMoney(purchase.cost / purchase.n), JA.FormatMoney(purchase.cost)) }
            end
            for _, sale in ipairs(d.sales) do
                local free = sale.n * (1 - sale.paid / sale.material)
                lines[#lines + 1] = { text = ("%s  Vendiste %s %s %s a %s (%s)%s"):format(date("%H:%M", sale.t),
                    RoundText(sale.n), JA.ItemName(sale.itemID), sale.channel == "vendor" and "al vendedor" or "en subasta",
                    JA.FormatMoney(sale.income / sale.n), JA.FormatMoney(sale.income),
                    free >= 1 and (", " .. RoundText(free) .. " sin coste") or "") .. (sale.shared and ", su parte" or "") }
            end
        end
    end
    return lines
end

local function CreateRow(parent)
    local row = CreateFrame("Button", nil, parent)
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    row.cells = {}
    local x = 0
    for i, column in ipairs(COLUMNS) do
        row.cells[i] = JA.CreateText(row, "GameFontHighlightSmall", x, nil, column[2])
        x = x + column[2]
    end
    row.text = JA.CreateText(row, "GameFontDisableSmall", 16)
    row:SetScript("OnClick", function()
        if not row.day then return end
        expanded[row.day] = not expanded[row.day] or nil
        JA.RefreshTab("history")
    end)
    return row
end

local function FillRow(row, line)
    row.day = line.day
    for i = 1, #COLUMNS do row.cells[i]:SetText(line.cells and line.cells[i] or "") end
    row.text:SetText(line.text or "")
end

-- What you have sold made from a material, or what you would make if nothing yet.
local function MadeFrom(itemID)
    local names, seen = {}, {}
    for _, sale in ipairs(H.DB().sales[itemID] or {}) do
        if sale.itemID ~= itemID and not seen[sale.itemID] then
            seen[sale.itemID] = true
            names[#names + 1] = JA.ItemName(sale.itemID)
        end
    end
    if #names == 0 then
        local conversion = JA.Conversion(itemID)
        names[1] = conversion and JA.ItemName(conversion.result)
    end
    return table.concat(names, ", ")
end

local function CreateMenuRow(parent)
    local row = CreateFrame("Button", nil, parent)
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    row.selected = row:CreateTexture(nil, "BACKGROUND")
    row.selected:SetAllPoints()
    row.selected:SetColorTexture(1, 0.82, 0, 0.15)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(26, 26)
    row.icon:SetPoint("LEFT", 4, 0)
    row.name = JA.CreateText(row, "GameFontHighlight", 36, -4, MENU_WIDTH - 40)
    row.made = JA.CreateText(row, "GameFontDisableSmall", 36, -20, MENU_WIDTH - 40)
    row.name:SetWordWrap(false)
    row.made:SetWordWrap(false)
    row:SetScript("OnClick", function() H.Open(row.material) end)
    return row
end

local function FillMenuRow(row, itemID)
    row.material = itemID
    row.icon:SetTexture(C_Item.GetItemIconByID(itemID))
    row.name:SetText(JA.ItemName(itemID))
    row.made:SetText(MadeFrom(itemID))
    row.selected:SetShown(itemID == material)
end

local function Render()
    local materials = H.MaterialsWithData()
    material = material or materials[1]
    local lines = {}
    if not material then
        tab.title:SetText("Historial de materiales")
        tab.summary:SetText("Aún no hay nada apuntado. Se rellena solo cuando compres materiales en la subasta "
            .. "y vendas lo que hagas con ellos.")
    else
        local days, r = H.Summary(material)
        lines = BuildLines(days)
        local conversion = JA.Conversion(material)
        tab.title:SetText(JA.ItemName(material) .. (conversion and " > " .. JA.ItemName(conversion.result) or ""))
        local parts = { "Ganado en total: " .. JA.SignedMoney(r.earned) }
        if r.remaining >= 1 then
            parts[#parts + 1] = ("Te quedan %s sin vender, que te costaron a %s"):format(RoundText(r.remaining),
                JA.FormatMoney(r.remainingCost / r.remaining))
        end
        if r.freeCount >= 1 then
            parts[#parts + 1] = ("Aparte, de lo que picaste o ya tenías: vendiste %s por %s"):format(RoundText(r.freeCount),
                JA.FormatMoney(r.freeIncome))
        end
        tab.summary:SetText(table.concat(parts, "\n"))
    end
    tab.menu:SetLines(materials)
    tab.list:SetLines(lines)
end

local function Create(frame)
    tab = frame
    tab.menu = JA.CreateList(tab, MENU_ROW_HEIGHT, CreateMenuRow, FillMenuRow, MENU_WIDTH)
    tab.menu.scroll:SetPoint("TOPLEFT", 0, 0)
    tab.menu.scroll:SetPoint("BOTTOMLEFT", 0, 0)
    tab.menu.scroll:SetWidth(MENU_WIDTH)

    local width = JA.CONTENT_WIDTH - LEFT
    tab.title = JA.CreateText(tab, "GameFontNormalLarge", LEFT, -3, width)
    tab.summary = JA.CreateText(tab, "GameFontHighlight", LEFT, -32, width)
    tab.summary:SetSpacing(3)
    local x = LEFT
    for _, column in ipairs(COLUMNS) do
        JA.CreateText(tab, "GameFontNormalSmall", x, -90):SetText(column[1])
        x = x + column[2]
    end
    tab.list = JA.CreateList(tab, ROW_HEIGHT, CreateRow, FillRow, width - 24)
    tab.list.scroll:SetPoint("TOPLEFT", LEFT, -108)
    tab.list.scroll:SetPoint("BOTTOMRIGHT", -24, 0)
end

-- With a material it opens on it; with nothing it toggles.
function H.Open(which)
    if not which then
        JA.ToggleWindow("history")
        return
    end
    if which ~= material then
        material = which
        wipe(expanded)
    end
    JA.OpenWindow("history")
end

JA.AddTab("history", "Historial", 2, Create, Render)
H.OnChange(function() JA.RefreshTab("history") end)

SLASH_HISTORIALMATERIALES1 = "/historial"
SlashCmdList["HISTORIALMATERIALES"] = function() H.Open() end
