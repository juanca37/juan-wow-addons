-- Historial de Materiales: the window. Opened with /historial.

local _, H = ...
local JA = JuansAddons

local WIDTH, ROW_HEIGHT = 560, 20
local COLUMNS = { { "Día", 80 }, { "Compraste", 75 }, { "A", 85 }, { "Vendiste", 75 }, { "A", 85 }, { "Ganaste", 110 } }
local GREEN, ORANGE = "|cff40ff40", "|cffff8040"

local window
local material
local expanded = {} -- [day] = true if its purchases and sales are shown

local function ItemName(itemID)
    local name = C_Item.GetItemNameByID(itemID)
    if not name then C_Item.RequestLoadItemDataByID(itemID) end
    return name or "..."
end

local function RoundText(n)
    return tostring(math.floor(n + 0.5))
end

local function SignedMoney(copper)
    if copper >= 0 then return GREEN .. "+" .. JA.FormatMoney(copper) .. "|r" end
    return ORANGE .. "-" .. JA.FormatMoney(-copper) .. "|r"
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
            hasSales and SignedMoney(d.income - d.cost) or "",
        } }
        if expanded[d.key] then
            for _, purchase in ipairs(d.purchases) do
                lines[#lines + 1] = { text = ("%s  Compraste %s a %s (%s)"):format(date("%H:%M", purchase.t),
                    RoundText(purchase.n), JA.FormatMoney(purchase.cost / purchase.n), JA.FormatMoney(purchase.cost)) }
            end
            for _, sale in ipairs(d.sales) do
                local free = sale.n * (1 - sale.paid / sale.material)
                lines[#lines + 1] = { text = ("%s  Vendiste %s %s %s a %s (%s)%s"):format(date("%H:%M", sale.t),
                    RoundText(sale.n), ItemName(sale.itemID), sale.channel == "vendor" and "al vendedor" or "en subasta",
                    JA.FormatMoney(sale.income / sale.n), JA.FormatMoney(sale.income),
                    free >= 1 and (", " .. RoundText(free) .. " sin coste") or "") }
            end
        end
    end
    return lines
end

local Render

local function CreateRow(i)
    local row = CreateFrame("Button", nil, window.list)
    row:SetSize(WIDTH - 50, ROW_HEIGHT)
    row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_HEIGHT)
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    row.cells = {}
    local x = 0
    for j, column in ipairs(COLUMNS) do
        row.cells[j] = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        row.cells[j]:SetPoint("LEFT", x, 0)
        row.cells[j]:SetWidth(column[2])
        row.cells[j]:SetJustifyH("LEFT")
        x = x + column[2]
    end
    row.text = row:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    row.text:SetPoint("LEFT", 16, 0)
    row:SetScript("OnClick", function()
        if not row.day then return end
        expanded[row.day] = not expanded[row.day] or nil
        Render()
    end)
    return row
end

function Render()
    if not window or not window:IsShown() then return end
    local materials = H.MaterialsWithData()
    material = material or materials[1]
    local lines = {}
    if not material then
        window.title:SetText("Historial de materiales")
        window.summary:SetText("Aún no hay nada apuntado. Se rellena solo cuando compres materiales en la subasta "
            .. "y vendas lo que hagas con ellos.")
    else
        local days, r = H.Summary(material)
        lines = BuildLines(days)
        local conversion = JA.Conversion(material)
        window.title:SetText(ItemName(material) .. (conversion and " > " .. ItemName(conversion.result) or ""))
        local parts = { "Ganado en total: " .. SignedMoney(r.earned) }
        if r.remaining >= 1 then
            parts[#parts + 1] = ("Te quedan %s sin vender, que te costaron a %s"):format(RoundText(r.remaining),
                JA.FormatMoney(r.remainingCost / r.remaining))
        end
        if r.freeCount >= 1 then
            parts[#parts + 1] = ("Aparte, de lo que picaste o ya tenías: vendiste %s por %s"):format(RoundText(r.freeCount),
                JA.FormatMoney(r.freeIncome))
        end
        window.summary:SetText(table.concat(parts, "\n"))
    end
    for _, button in ipairs({ window.prevButton, window.nextButton }) do button:SetShown(#materials > 1) end
    for i, line in ipairs(lines) do
        local row = window.rows[i] or CreateRow(i)
        window.rows[i] = row
        row.day = line.day
        for j = 1, #COLUMNS do row.cells[j]:SetText(line.cells and line.cells[j] or "") end
        row.text:SetText(line.text or "")
        row:Show()
    end
    for i = #lines + 1, #window.rows do window.rows[i]:Hide() end
    window.list:SetHeight(math.max(#lines * ROW_HEIGHT, 1))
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
    Render()
end

local function CreateStepButton(label, step)
    local button = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
    button:SetSize(24, 22)
    button:SetText(label)
    button:SetScript("OnClick", function() ChangeMaterial(step) end)
    return button
end

local function CreateWindow()
    window = CreateFrame("Frame", "JuansAddonsMaterialHistory", UIParent, "BackdropTemplate")
    window:Hide()
    window:SetSize(WIDTH, 420)
    window:SetPoint("CENTER")
    window:SetFrameStrata("DIALOG")
    window:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 14,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    window:SetBackdropColor(0.05, 0.05, 0.08, 0.97)
    window:SetClampedToScreen(true)
    window:EnableMouse(true)
    window:SetMovable(true)
    window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart", window.StartMoving)
    window:SetScript("OnDragStop", window.StopMovingOrSizing)
    table.insert(UISpecialFrames, "JuansAddonsMaterialHistory") -- closes with Escape

    local closeButton = CreateFrame("Button", nil, window, "UIPanelCloseButton")
    closeButton:SetPoint("TOPRIGHT", 0, 0)
    window.prevButton, window.nextButton = CreateStepButton("<", -1), CreateStepButton(">", 1)
    window.prevButton:SetPoint("TOPLEFT", 14, -12)
    window.nextButton:SetPoint("LEFT", window.prevButton, "RIGHT", 2, 0)
    window.title = window:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    window.title:SetPoint("LEFT", window.nextButton, "RIGHT", 10, 0)
    window.summary = window:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    window.summary:SetPoint("TOPLEFT", 16, -44)
    window.summary:SetWidth(WIDTH - 32)
    window.summary:SetJustifyH("LEFT")
    window.summary:SetSpacing(3)

    local x = 16
    for _, column in ipairs(COLUMNS) do
        local header = window:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
        header:SetPoint("TOPLEFT", x, -104)
        header:SetText(column[1])
        x = x + column[2]
    end
    local scroll = CreateFrame("ScrollFrame", nil, window, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 16, -122)
    scroll:SetPoint("BOTTOMRIGHT", -34, 14)
    window.list = CreateFrame("Frame", nil, scroll)
    window.list:SetSize(WIDTH - 50, 1)
    scroll:SetScrollChild(window.list)
    window.rows = {}
end

-- With a material it opens on it; with nothing it toggles.
function H.Open(which)
    if not window then CreateWindow() end
    if window:IsShown() and (not which or which == material) then
        window:Hide()
        return
    end
    if which and which ~= material then
        material = which
        wipe(expanded)
    end
    window:Show()
    Render()
end

H.OnChange(function() Render() end)

SLASH_HISTORIALMATERIALES1 = "/historial"
SlashCmdList["HISTORIALMATERIALES"] = function() H.Open() end
