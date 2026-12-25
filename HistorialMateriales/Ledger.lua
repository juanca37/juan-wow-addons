-- Historial de Materiales (material history): the ledger.
-- Every purchase is a lot. Selling crafted items consumes the lots in order, from
-- oldest to newest, which tells what they cost. Gathered materials and whatever
-- you already had are lots with no cost.
--
-- HistorialMaterialesDB = {
--   lots  = { [material] = { { t, kind, n, remaining, cost }, ... } },
--            kind: "purchase", "free" (no cost) or "returned" (bought back from the vendor)
--   sales = { [material] = { { t, itemID, channel, n, income, material, paid, cost }, ... } },
--            material: units of material consumed; paid: how many of them were bought
--   initialStock = { [material] = true }, initialAuctions = true once recorded
-- }

local _, H = ...
local JA = JuansAddons
JA.History = H

local onChange

-- Data saved by 3.6.0.
local KINDS = { compra = "purchase", libre = "free", devuelto = "returned" }
local CHANNELS = { vendedor = "vendor", subasta = "auction" }
local function Migrate(db)
    JA.RenameKeys(db, { lotes = "lots", ventas = "sales", previo = "initialStock", previoSubasta = "initialAuctions" })
    for _, lots in pairs(db.lots or {}) do
        for _, lot in ipairs(lots) do
            JA.RenameKeys(lot, { tipo = "kind", queda = "remaining", coste = "cost" })
            lot.kind = KINDS[lot.kind] or lot.kind
        end
    end
    for _, sales in pairs(db.sales or {}) do
        for _, sale in ipairs(sales) do
            JA.RenameKeys(sale, { objeto = "itemID", donde = "channel", ingreso = "income", pagado = "paid", coste = "cost" })
            sale.channel = CHANNELS[sale.channel] or sale.channel
        end
    end
end

function H.DB()
    HistorialMaterialesDB = HistorialMaterialesDB or {}
    local db = HistorialMaterialesDB
    if db.lotes or db.ventas then Migrate(db) end
    db.lots, db.sales, db.initialStock = db.lots or {}, db.sales or {}, db.initialStock or {}
    return db
end

function H.OnChange(func)
    onChange = func
end

local function NotifyChange()
    if onChange then onChange() end
end

local function GetList(tbl, material)
    tbl[material] = tbl[material] or {}
    return tbl[material]
end

function H.DayKey(t)
    return date("%Y-%m-%d", t)
end

-- The material an item is made from and how much each one uses. A material sold
-- raw uses itself. nil if it is not tracked.
function H.SourceMaterial(itemID)
    local direct, candidate, ratio
    for _, material in ipairs(JA.Materials()) do
        local recipe = JA.OptionsFor(material)[itemID]
        if recipe and (not candidate or JA.ChosenResult(material) == itemID) then
            candidate, ratio = material, recipe.uses / recipe.makes
        end
        direct = direct or material == itemID
    end
    if candidate then return candidate, ratio end
    if direct then return itemID, 1 end
end

function H.IsMaterial(itemID)
    for _, material in ipairs(JA.Materials()) do
        if material == itemID then return true end
    end
    return false
end

-- ----------------------------------------------------------------------------
-- RECORDING
-- ----------------------------------------------------------------------------

function H.RecordPurchase(material, n, cost)
    table.insert(GetList(H.DB().lots, material), { t = time(), kind = "purchase", n = n, remaining = n, cost = cost })
    NotifyChange()
end

-- Material that cost nothing. `asOldest` puts it before every other lot.
function H.RecordFree(material, n, asOldest)
    if n <= 0 then return end
    local lots = GetList(H.DB().lots, material)
    local last = lots[#lots]
    if asOldest then
        table.insert(lots, 1, { t = time(), kind = "free", n = n, remaining = n, cost = 0 })
    elseif last and last.kind == "free" and H.DayKey(last.t) == H.DayKey(time()) then
        last.n, last.remaining = last.n + n, last.remaining + n
    else
        lots[#lots + 1] = { t = time(), kind = "free", n = n, remaining = n, cost = 0 }
    end
    NotifyChange()
end

-- Consumes material from the lots. Returns how much was bought and what it cost.
local function ConsumeLots(material, quantity)
    local paid, cost = 0, 0
    for _, lot in ipairs(GetList(H.DB().lots, material)) do
        if quantity <= 0 then break end
        local n = math.min(lot.remaining, quantity)
        if n > 0 then
            lot.remaining, quantity = lot.remaining - n, quantity - n
            if lot.kind ~= "free" then
                paid, cost = paid + n, cost + lot.cost * n / lot.n
            end
        end
    end
    return paid, cost
end

-- `income` is what you receive, after the cut. `channel`: "vendor" or "auction".
function H.RecordSale(itemID, n, income, channel)
    local material, ratio = H.SourceMaterial(itemID)
    if not material or n <= 0 then return end
    local spent = n * ratio
    local paid, cost = ConsumeLots(material, spent)
    local sales = GetList(H.DB().sales, material)
    local sale = sales[#sales]
    -- Consecutive identical sales on the same day are merged.
    if not (sale and sale.itemID == itemID and sale.channel == channel and H.DayKey(sale.t) == H.DayKey(time())) then
        sale = { itemID = itemID, channel = channel, n = 0, income = 0, material = 0, paid = 0, cost = 0 }
        sales[#sales + 1] = sale
    end
    sale.t = time()
    sale.n, sale.income, sale.material = sale.n + n, sale.income + income, sale.material + spent
    sale.paid, sale.cost = sale.paid + paid, sale.cost + cost
    NotifyChange()
end

-- Buying back from the vendor undoes the sale and returns the material with its cost.
function H.RecordBuyback(itemID, n)
    local material = H.SourceMaterial(itemID)
    if not material then return end
    local sales = GetList(H.DB().sales, material)
    for i = #sales, 1, -1 do
        local sale = sales[i]
        if sale.itemID == itemID and sale.channel == "vendor" then
            local share = math.min(n / sale.n, 1)
            local paid, free = sale.paid * share, (sale.material - sale.paid) * share
            local lots = GetList(H.DB().lots, material)
            if free > 0 then
                table.insert(lots, 1, { t = sale.t, kind = "free", n = free, remaining = free, cost = 0 })
            end
            if paid > 0 then
                table.insert(lots, 1, { t = sale.t, kind = "returned", n = paid, remaining = paid, cost = sale.cost * share })
            end
            for _, field in ipairs({ "n", "income", "material", "paid", "cost" }) do
                sale[field] = sale[field] * (1 - share)
            end
            if share == 1 then table.remove(sales, i) end
            NotifyChange()
            return
        end
    end
end

-- ----------------------------------------------------------------------------
-- QUERIES
-- ----------------------------------------------------------------------------

-- Unit price, quantity and time of the last purchase, or nil.
function H.LastPurchase(material)
    local lots = H.DB().lots[material] or {}
    for i = #lots, 1, -1 do
        if lots[i].kind == "purchase" then
            return lots[i].cost / lots[i].n, lots[i].n, lots[i].t
        end
    end
end

-- Materials with any purchase or sale, most recently used first.
function H.MaterialsWithData()
    local lastUsed = {}
    for material, lots in pairs(H.DB().lots) do
        for _, lot in ipairs(lots) do
            if lot.kind == "purchase" then lastUsed[material] = math.max(lastUsed[material] or 0, lot.t) end
        end
    end
    for material, sales in pairs(H.DB().sales) do
        for _, sale in ipairs(sales) do lastUsed[material] = math.max(lastUsed[material] or 0, sale.t) end
    end
    local list = {}
    for material in pairs(lastUsed) do list[#list + 1] = material end
    table.sort(list, function(a, b)
        if lastUsed[a] ~= lastUsed[b] then return lastUsed[a] > lastUsed[b] end
        return a < b
    end)
    return list
end

-- The days of a material, newest first, and the summary. Earnings only count what
-- was made from bought material; the rest goes into the free* fields.
function H.Summary(material)
    local days, byDay = {}, {}
    local summary = { earned = 0, remaining = 0, remainingCost = 0, freeCount = 0, freeIncome = 0 }
    local function GetDay(t)
        local key = H.DayKey(t)
        if not byDay[key] then
            byDay[key] = { key = key, purchases = {}, sales = {}, bought = 0, spent = 0,
                sold = 0, income = 0, cost = 0 }
            days[#days + 1] = byDay[key]
        end
        return byDay[key]
    end
    for _, lot in ipairs(H.DB().lots[material] or {}) do
        if lot.kind == "purchase" then
            local day = GetDay(lot.t)
            day.purchases[#day.purchases + 1] = lot
            day.bought, day.spent = day.bought + lot.n, day.spent + lot.cost
        end
        if lot.kind ~= "free" then
            summary.remaining = summary.remaining + lot.remaining
            summary.remainingCost = summary.remainingCost + lot.cost * lot.remaining / lot.n
        end
    end
    for _, sale in ipairs(H.DB().sales[material] or {}) do
        local day = GetDay(sale.t)
        day.sales[#day.sales + 1] = sale
        local share = sale.paid / sale.material
        day.sold, day.income = day.sold + sale.n * share, day.income + sale.income * share
        day.cost = day.cost + sale.cost
        summary.earned = summary.earned + sale.income * share - sale.cost
        summary.freeCount = summary.freeCount + sale.n * (1 - share)
        summary.freeIncome = summary.freeIncome + sale.income * (1 - share)
    end
    table.sort(days, function(a, b) return a.key > b.key end)
    return days, summary
end
