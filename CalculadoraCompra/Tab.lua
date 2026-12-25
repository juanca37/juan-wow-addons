-- Calculadora de Compra: the tab in the main window. Away from the auction house
-- there are no listings to read, so it uses the last price Auctionator has seen.

local JA = JuansAddons

local COLUMNS = {
    { "Compras", 170 }, { "Precio", 85 }, { "Para hacer", 190 }, { "Ganas con cada uno", 135 }, { "Por hora fabricando", 140 },
}

local function CreateRow(parent)
    local row = CreateFrame("Frame", nil, parent)
    row.cells = {}
    local x = 0
    for i, column in ipairs(COLUMNS) do
        row.cells[i] = JA.CreateText(row, "GameFontHighlightSmall", x, nil, column[2])
        x = x + column[2]
    end
    return row
end

local function FillRow(row, line)
    local result = JA.ItemName(line.result)
    row.cells[1]:SetText(JA.ItemName(line.material))
    row.cells[2]:SetText(line.price and JA.FormatMoney(line.price) or "sin precio")
    row.cells[3]:SetText(line.enabled and result or "|cff909090" .. result .. "|r")
    row.cells[4]:SetText(line.profit and JA.SignedMoney(line.profit) or "")
    row.cells[5]:SetText(line.hourly and JA.SignedMoney(line.hourly) or line.profit and "?" or "")
end

local function Create(frame)
    local help = JA.CreateText(frame, "GameFontHighlightSmall", 0, 0, JA.CONTENT_WIDTH)
    help:SetText("Con el precio más barato que vio Auctionator, y ya sin la comisión. Por hora cuenta todos los pasos: "
        .. "fundir el mineral y luego hacer el acero.\nEn gris, las recetas que no tienes marcadas y dejarían dinero. "
        .. "Con un ? falta saber cuánto tarda: abre la ventana de esa profesión.")
    help:SetSpacing(2)
    local x = 0
    for _, column in ipairs(COLUMNS) do
        JA.CreateText(frame, "GameFontNormalSmall", x, -48):SetText(column[1])
        x = x + column[2]
    end
    frame.list = JA.CreateList(frame, 20, CreateRow, FillRow)
    frame.list.scroll:SetPoint("TOPLEFT", 0, -66)
    frame.list.scroll:SetPoint("BOTTOMRIGHT", -24, 0)
end

-- One way of using a material bought at `price`: { material, price, result, enabled,
-- profit = per unit of material, hourly }.
local function BuildLine(material, price, option)
    local line = { material = material, price = price, result = option.result, enabled = option.enabled }
    local unit, othersPrice = JA.UnitValue(option.result), JA.OthersPrice(option, true)
    if price and unit and othersPrice then
        local perCraft = unit * option.makes - othersPrice - price * option.uses
        local seconds = JA.OptionSeconds(option)
        line.profit = perCraft / option.uses
        line.hourly = seconds and perCraft * 3600 / seconds
    end
    return line
end

-- Whatever pays the most per hour first; the ones without a price go last.
local function Render(frame)
    local lines = {}
    for _, material in ipairs(JA.Materials()) do
        local price = JA.AuctionPrice(nil, material)
        for _, option in ipairs(JA.Options(material)) do
            local line = BuildLine(material, price > 0 and price or nil, option)
            if option.enabled or (line.profit or 0) > 0 then lines[#lines + 1] = line end
        end
    end
    table.sort(lines, function(a, b)
        local x, y = a.hourly or -math.huge, b.hourly or -math.huge
        if x ~= y then return x > y end
        x, y = a.profit or -math.huge, b.profit or -math.huge
        if x ~= y then return x > y end
        if a.material ~= b.material then return a.material < b.material end
        return a.result < b.result
    end)
    frame.list:SetLines(lines)
end

JA.AddTab("calculator", "Calculadora", 3, Create, function(frame)
    JA.Cached(function() Render(frame) end)
end)
