-- Calculadora de Compra: the tab in the main window. Away from the auction house
-- there are no listings to read, so it uses the last price Auctionator has seen.

local JA = JuansAddons

local COLUMNS = { { "Material", 170 }, { "Precio", 85 }, { "Para hacer", 170 }, { "Ganas con cada uno", 130 } }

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
    row.cells[1]:SetText(JA.ItemName(line.material))
    row.cells[2]:SetText(line.price and JA.FormatMoney(line.price) or "sin precio")
    row.cells[3]:SetText(JA.ItemName(line.result))
    row.cells[4]:SetText(line.profit and JA.SignedMoney(line.profit) or "")
end

local function Create(frame)
    local help = JA.CreateText(frame, "GameFontHighlightSmall", 0, 0, JA.CONTENT_WIDTH)
    help:SetText("Con el último precio que ha visto Auctionator, sin la comisión de lo que vendas en subasta. "
        .. "Abre el material en la subasta para ver cuántos hay y a qué precio.")
    local x = 0
    for _, column in ipairs(COLUMNS) do
        JA.CreateText(frame, "GameFontNormalSmall", x, -38):SetText(column[1])
        x = x + column[2]
    end
    frame.list = JA.CreateList(frame, 20, CreateRow, FillRow)
    frame.list.scroll:SetPoint("TOPLEFT", 0, -56)
    frame.list.scroll:SetPoint("BOTTOMRIGHT", -24, 0)
end

-- The most profitable first; the ones without a price go last.
local function Render(frame)
    local lines = {}
    for _, material in ipairs(JA.Materials()) do
        local conversion = JA.Conversion(material)
        if conversion then
            local price = JA.AuctionPrice(nil, material)
            local unit = JA.UnitValue(conversion.result)
            local line = { material = material, result = conversion.result, price = price > 0 and price or nil }
            if line.price and unit then line.profit = unit * conversion.makes / conversion.uses - price end
            lines[#lines + 1] = line
        end
    end
    table.sort(lines, function(a, b)
        local x, y = a.profit or -math.huge, b.profit or -math.huge
        if x ~= y then return x > y end
        return a.material < b.material
    end)
    frame.list:SetLines(lines)
end

JA.AddTab("calculator", "Calculadora", 3, Create, Render)
