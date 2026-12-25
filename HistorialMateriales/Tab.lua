-- Historial de Materiales: the tab. Opened with /historial or /juan.

local _, H = ...
local JA = JuansAddons

local ROW_HEIGHT = 20
local COLUMNS = { { "Día", 80 }, { "Compraste", 75 }, { "A", 85 }, { "Vendiste", 75 }, { "A", 85 }, { "Ganaste", 110 } }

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
    tab.prevButton:SetShown(#materials > 1)
    tab.nextButton:SetShown(#materials > 1)
    tab.list:SetLines(lines)
end

local function ChangeMaterial(step)
    local materials = H.MaterialsWithData()
    if #materials == 0 then return end
    local current = 1
    for i, m in ipairs(materials) do
        if m == material then current = i end
    end
    material = materials[(current - 1 + step) % #materials + 1]
    wipe(expanded)
    JA.RefreshTab("history")
end

local function CreateStepButton(label, step, x)
    local button = CreateFrame("Button", nil, tab, "UIPanelButtonTemplate")
    button:SetSize(24, 22)
    button:SetPoint("TOPLEFT", x, 0)
    button:SetText(label)
    button:SetScript("OnClick", function() ChangeMaterial(step) end)
    return button
end

local function Create(frame)
    tab = frame
    tab.prevButton, tab.nextButton = CreateStepButton("<", -1, 0), CreateStepButton(">", 1, 26)
    tab.title = JA.CreateText(tab, "GameFontNormalLarge", 60, -3)
    tab.summary = JA.CreateText(tab, "GameFontHighlight", 0, -32, JA.CONTENT_WIDTH)
    tab.summary:SetSpacing(3)
    local x = 0
    for _, column in ipairs(COLUMNS) do
        JA.CreateText(tab, "GameFontNormalSmall", x, -90):SetText(column[1])
        x = x + column[2]
    end
    tab.list = JA.CreateList(tab, ROW_HEIGHT, CreateRow, FillRow)
    tab.list.scroll:SetPoint("TOPLEFT", 0, -108)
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
