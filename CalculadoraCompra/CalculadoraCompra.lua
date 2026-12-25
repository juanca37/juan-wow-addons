-- Calculadora de Compra (purchase calculator)
-- When you look up a material you turn into something else at the auction house
-- (cloth into bandages), it shows your profit depending on how high you buy.
-- On a results list it shows which of those materials are worth opening.
-- It only reads the list already on screen: it never searches or buys anything.
--
-- What each material is crafted into is chosen in the Juan's Addons options.

local JA = JuansAddons

local MAX_RETRIES = 10
local MAX_LINES = 10
local WIDTH = 360
local CRAFT_BATCHES = { 1, 10, 20, 50, 100 } -- how many crafts to show when crafting loses money
local COLUMNS = { 75, 60, 85, 115 }
local GREEN, ORANGE, GREY = "|cff40ff40", "|cffff8040", "|cffb0b0b0"

local panel
local lastEvent = "ninguno" -- last auction house event, for /compra
local found = {} -- [material] = lowest price in the results list
local lastRequested -- { material, quantity } from the last time you pressed buy
local current -- { material, listings = { { price, quantity } }, complete, quantity }

-- ----------------------------------------------------------------------------
-- READING THE LIST
-- ----------------------------------------------------------------------------

-- Materials are usually commodities: you pick a quantity and get the cheapest ones.
local function ReadCommodityListings(itemID)
    local listings = {}
    for i = 1, C_AuctionHouse.GetNumCommoditySearchResults(itemID) do
        local row = C_AuctionHouse.GetCommoditySearchResultInfo(itemID, i)
        local quantity = row and row.quantity - (row.numOwnerItems or 0) or 0
        if quantity > 0 then listings[#listings + 1] = { price = row.unitPrice, quantity = quantity } end
    end
    return listings, C_AuctionHouse.HasFullCommoditySearchResults(itemID)
end

-- Everything else also comes with the price of a single unit.
local function ReadItemListings(itemKey)
    local listings = {}
    for i = 1, C_AuctionHouse.GetNumItemSearchResults(itemKey) do
        local row = C_AuctionHouse.GetItemSearchResultInfo(itemKey, i)
        if row and (row.buyoutAmount or 0) > 0 and row.quantity > 0
            and not row.containsOwnerItem and not row.containsAccountItem then
            listings[#listings + 1] = { price = row.buyoutAmount, quantity = row.quantity }
        end
    end
    return listings, C_AuctionHouse.HasFullItemSearchResults(itemKey)
end

-- ----------------------------------------------------------------------------
-- THE MATH
-- ----------------------------------------------------------------------------

-- What each crafted item sells for: to the vendor, and at auction after the cut.
-- nil if the game has not loaded it yet.
local function SalePrices(result)
    local vendor = select(11, C_Item.GetItemInfo(result))
    if not vendor then return nil end
    return vendor, JA.AuctionPrice(nil, result) * (1 - JA.AUCTION_CUT)
end

-- Profit from buying `units` that cost `cost` in total.
local function Profit(units, cost, salePrice, conversion)
    return math.floor(units / conversion.uses) * conversion.makes * salePrice - cost
end

-- One step per price that makes money: if you buy up to that price, how many you
-- get, the profit on the most expensive one and the total profit.
local function ProfitSteps(listings, salePrice, conversion)
    local perMaterial = salePrice * conversion.makes / conversion.uses
    local list, units, cost = {}, 0, 0
    for i, listing in ipairs(listings) do
        if listing.price >= perMaterial then break end
        units, cost = units + listing.quantity, cost + listing.price * listing.quantity
        local nextListing = listings[i + 1]
        if not nextListing or nextListing.price ~= listing.price then
            list[#list + 1] = { price = listing.price, units = units, each = perMaterial - listing.price,
                total = Profit(units, cost, salePrice, conversion) }
        end
    end
    return list
end

-- With many prices only a few spread-out ones are shown, always including the
-- cheapest and the most expensive.
local function Sample(list)
    if #list <= MAX_LINES then return list end
    local short = {}
    for i = 0, MAX_LINES - 1 do
        short[#short + 1] = list[1 + math.floor(i * (#list - 1) / (MAX_LINES - 1) + 0.5)]
    end
    return short
end

-- ----------------------------------------------------------------------------
-- WHAT YOU ARE ABOUT TO BUY
-- ----------------------------------------------------------------------------

-- Quantity entered in the buy window, either Blizzard's or Auctionator's. nil if
-- unknown.
local function SelectedQuantity()
    local blizzardFrame = AuctionHouseFrame and AuctionHouseFrame.CommoditiesBuyFrame
    if blizzardFrame and blizzardFrame:IsVisible() and blizzardFrame.BuyDisplay then
        if blizzardFrame.BuyDisplay:GetItemID() ~= current.material then return nil end
        return blizzardFrame.BuyDisplay:GetQuantitySelected()
    end
    local auctionatorFrame = AuctionatorBuyCommodityFrame
    if auctionatorFrame and auctionatorFrame:IsVisible() then
        if type(auctionatorFrame.selectedQuantity) == "number" then return auctionatorFrame.selectedQuantity end
        local input = auctionatorFrame.DetailsContainer and auctionatorFrame.DetailsContainer.Quantity
        if input and input.GetNumber then return input:GetNumber() end
    end
    return lastRequested and lastRequested.material == current.material and lastRequested.quantity or nil
end

-- Units, cost and highest price when buying `quantity`, cheapest first.
local function PurchaseCost(listings, quantity)
    local units, cost, highestPrice = 0, 0, 0
    for _, listing in ipairs(listings) do
        local n = math.min(quantity - units, listing.quantity)
        if n <= 0 then break end
        units, cost, highestPrice = units + n, cost + n * listing.price, listing.price
    end
    return units, cost, highestPrice
end

-- When there is no profit, what it costs to craft a few to level the profession:
-- one row per batch, as far as the listed material goes.
local function Losses(listings, salePrice, conversion)
    local available = 0
    for _, listing in ipairs(listings) do available = available + listing.quantity end
    local rows = {}
    for _, crafts in ipairs(CRAFT_BATCHES) do
        local quantity = crafts * conversion.uses
        if quantity > available then break end
        local _, cost, highestPrice = PurchaseCost(listings, quantity)
        local total = Profit(quantity, cost, salePrice, conversion)
        rows[#rows + 1] = { crafts = crafts, highestPrice = highestPrice, each = total / crafts, total = total }
    end
    return rows
end

-- ----------------------------------------------------------------------------
-- PANEL
-- ----------------------------------------------------------------------------

-- "+40c" in green or "-10c" in orange.
local function SignedMoney(copper)
    if copper >= 0 then return GREEN .. "+" .. JA.FormatMoney(copper) .. "|r" end
    return ORANGE .. "-" .. JA.FormatMoney(-copper) .. "|r"
end

-- `columns` is a list of rows with four texts each, or nil.
local function Layout(title, text, columns, footer)
    panel.title:SetText(title)
    panel.text:SetText(text)
    for i, column in ipairs(panel.columns) do
        local lines = {}
        for j, row in ipairs(columns or {}) do lines[j] = row[i] end
        column:SetText(table.concat(lines, "\n"))
    end
    panel.footer:SetText(footer or "")
    local tableHeight = columns and panel.columns[1]:GetStringHeight() or 0
    panel.footer:ClearAllPoints()
    panel.footer:SetPoint("TOPLEFT", panel.text, "BOTTOMLEFT", 0, -20 - tableHeight)
    local button = panel.history and 26 or 0
    panel:SetHeight(panel.title:GetStringHeight() + panel.text:GetStringHeight() + tableHeight
        + (footer and panel.footer:GetStringHeight() or 0) + 60 + button)
    panel:Show()
end

-- The results list: the cheapest of each material and its profit.
local function RenderResults()
    local rows, missing = {}, false
    for material, price in pairs(found) do
        local conversion = JA.Conversion(material)
        local vendor, auction
        if conversion then vendor, auction = SalePrices(conversion.result) end
        if vendor then
            local profit = math.max(vendor, auction) * conversion.makes / conversion.uses - price
            rows[#rows + 1] = { material = material, price = price, profit = profit }
        elseif conversion then
            C_Item.RequestLoadItemDataByID(conversion.result)
            missing = true
        end
    end
    if #rows == 0 then
        panel:Hide()
        return missing
    end
    table.sort(rows, function(a, b)
        if a.profit ~= b.profit then return a.profit > b.profit end
        return a.material < b.material
    end)
    local parts = {}
    for i = 1, math.min(#rows, MAX_LINES) do
        local row = rows[i]
        parts[i] = ("%s\n%s con el más barato (%s)"):format(C_Item.GetItemNameByID(row.material) or "?",
            SignedMoney(row.profit), JA.FormatMoney(row.price))
    end
    Layout("Materiales para fabricar", table.concat(parts, "\n\n"), nil,
        GREY .. "Abre uno para ver cuánto ganas con cada precio.|r")
    return missing
end

local function Render()
    if not current then
        if panel then RenderResults() end
        return
    end
    local conversion = JA.Conversion(current.material)
    if not conversion then
        if panel then panel:Hide() end
        return
    end
    local vendor, auction = SalePrices(conversion.result)
    if not vendor then
        panel:Hide()
        return
    end
    local title = ("%s > %s"):format(C_Item.GetItemNameByID(current.material) or "?",
        C_Item.GetItemNameByID(conversion.result) or "?")
    local listings = current.listings
    if #listings == 0 then
        Layout(title, "No hay ninguno a la venta.")
        return
    end

    -- The vendor always pays. The auction price only counts if the vendor gives no profit.
    local salePrice, channel = vendor, "al vendedor"
    local steps = ProfitSteps(listings, salePrice, conversion)
    if #steps == 0 and auction > vendor then
        salePrice, channel = auction, "en subasta, si se vende"
        steps = ProfitSteps(listings, salePrice, conversion)
    end
    local text = ("Cada uno: %s %s"):format(JA.FormatMoney(salePrice), channel)

    current.quantity = SelectedQuantity()
    local units, cost, highestPrice = PurchaseCost(listings, current.quantity or 0)
    if units > 1 then
        text = text .. ("\n\nSi compras %d, hasta %s:\nTe cuestan %s\nCon el más caro: %s\nEn total: %s"):format(
            units, JA.FormatMoney(highestPrice), JA.FormatMoney(cost),
            SignedMoney(salePrice * conversion.makes / conversion.uses - highestPrice),
            SignedMoney(Profit(units, cost, salePrice, conversion)))
    end

    local footer = {}
    local history = JA.History
    if history then
        local price, howMany, t = history.LastPurchase(current.material)
        if price then
            footer[1] = ("Tu última compra: %d a %s (%s)"):format(howMany, JA.FormatMoney(price), history.DayName(t):lower())
        end
    end
    local columns
    if #steps == 0 then
        text = text .. ("\n\n%sNo compensa comprar.|r Si es para subir la profesión, perderías:"):format(ORANGE)
        columns = { { GREY .. "Fabricas|r", GREY .. "Hasta|r", GREY .. "Cada vez|r", GREY .. "En total|r" } }
        for _, p in ipairs(Losses(listings, salePrice, conversion)) do
            columns[#columns + 1] = { tostring(p.crafts), JA.FormatMoney(p.highestPrice), SignedMoney(p.each), SignedMoney(p.total) }
        end
    else
        columns = { { GREY .. "Hasta|r", GREY .. "Compras|r", GREY .. "El más caro|r", GREY .. "En total|r" } }
        for _, e in ipairs(Sample(steps)) do
            columns[#columns + 1] = { JA.FormatMoney(e.price), tostring(e.units), SignedMoney(e.each), SignedMoney(e.total) }
        end
        -- The game delivers the list in parts: there may be more profitable ones.
        if not current.complete and steps[#steps].price == listings[#listings].price then
            footer[#footer + 1] = "Puede haber más: baja en la lista para cargarlos."
        end
    end
    if salePrice == vendor and auction > vendor then
        footer[#footer + 1] = ("En subasta sacarías %s por cada uno, si se vende."):format(JA.FormatMoney(auction))
    end
    Layout(title, text, columns, #footer > 0 and GREY .. table.concat(footer, "\n") .. "|r" or nil)
end

local function CreateText(font, width)
    local text = panel:CreateFontString(nil, "ARTWORK", font)
    text:SetWidth(width)
    text:SetJustifyH("LEFT")
    text:SetSpacing(3)
    return text
end

local function CreatePanel()
    panel = CreateFrame("Frame", nil, AuctionHouseFrame or UIParent, "BackdropTemplate")
    panel:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 14,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    panel:SetBackdropColor(0.05, 0.05, 0.08, 0.95)
    panel:SetWidth(WIDTH)
    if AuctionHouseFrame then
        panel:SetPoint("TOPLEFT", AuctionHouseFrame, "TOPRIGHT", 6, -20)
    else
        panel:SetPoint("CENTER")
    end
    panel:SetFrameStrata("HIGH")
    panel:SetClampedToScreen(true)
    panel:EnableMouse(true)
    panel:SetMovable(true)
    panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnDragStart", panel.StartMoving)
    panel:SetScript("OnDragStop", panel.StopMovingOrSizing)
    -- The quantity changes when you click a price or type it: poll a few times per second.
    local elapsed = 0
    panel:SetScript("OnUpdate", function(_, delta)
        elapsed = elapsed + delta
        if elapsed < 0.2 then return end
        elapsed = 0
        if current and SelectedQuantity() ~= current.quantity then Render() end
    end)

    local closeButton = CreateFrame("Button", nil, panel, "UIPanelCloseButton")
    closeButton:SetPoint("TOPRIGHT", 0, 0)

    panel.title = CreateText("GameFontNormal", WIDTH - 50)
    panel.title:SetPoint("TOPLEFT", 12, -12)
    panel.text = CreateText("GameFontHighlight", WIDTH - 24)
    panel.text:SetPoint("TOPLEFT", panel.title, "BOTTOMLEFT", 0, -10)
    panel.columns = {}
    local x = 0
    for i, width in ipairs(COLUMNS) do
        panel.columns[i] = CreateText("GameFontHighlightSmall", width)
        panel.columns[i]:SetPoint("TOPLEFT", panel.text, "BOTTOMLEFT", x, -12)
        x = x + width
    end
    panel.footer = CreateText("GameFontHighlightSmall", WIDTH - 24)
    if JA.History then
        panel.history = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
        panel.history:SetSize(90, 22)
        panel.history:SetPoint("BOTTOMRIGHT", -10, 10)
        panel.history:SetText("Historial")
        panel.history:SetScript("OnClick", function() JA.History.Open(current and current.material) end)
    end
end

-- The name and price of the crafted item can take a while to arrive.
local function RenderWhenLoaded(request, result, retries)
    if current ~= request then return end
    if C_Item.GetItemInfo(result) or retries == 0 then
        Render()
        return
    end
    C_Item.RequestLoadItemDataByID(result)
    C_Timer.After(0.3, function() RenderWhenLoaded(request, result, retries - 1) end)
end

local function ShowMaterial(material, listings, complete)
    table.sort(listings, function(a, b) return a.price < b.price end)
    local request = { material = material, listings = listings, complete = complete }
    current = request
    local conversion = JA.Conversion(material)
    if not conversion then
        Render()
        return
    end
    if not panel then CreatePanel() end
    RenderWhenLoaded(request, conversion.result, MAX_RETRIES)
end

local retryPending = false
local function ShowResults(retries)
    current = nil
    if not next(found) then
        if panel then panel:Hide() end
        return
    end
    if not panel then CreatePanel() end
    if RenderResults() and retries > 0 and not retryPending then
        retryPending = true
        C_Timer.After(0.3, function()
            retryPending = false
            if not current and next(found) then ShowResults(retries - 1) end
        end)
    end
end

local function AddResults(results)
    for _, row in ipairs(results or {}) do
        local id = row.itemKey.itemID
        if row.minPrice > 0 and row.totalQuantity > 0 and JA.Conversion(id) then
            found[id] = math.min(found[id] or math.huge, row.minPrice)
        end
    end
    ShowResults(MAX_RETRIES)
end

local events = CreateFrame("Frame")
events:RegisterEvent("COMMODITY_SEARCH_RESULTS_UPDATED")
events:RegisterEvent("COMMODITY_SEARCH_RESULTS_ADDED")
events:RegisterEvent("ITEM_SEARCH_RESULTS_UPDATED")
events:RegisterEvent("ITEM_SEARCH_RESULTS_ADDED")
events:RegisterEvent("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
events:RegisterEvent("AUCTION_HOUSE_BROWSE_RESULTS_ADDED")
events:RegisterEvent("AUCTION_HOUSE_CLOSED")
events:SetScript("OnEvent", function(_, event, payload)
    if event == "AUCTION_HOUSE_CLOSED" then
        current, lastRequested = nil, nil
        wipe(found)
        if panel then panel:Hide() end
        return
    end
    if event == "COMMODITY_PURCHASE_SUCCEEDED" then
        lastRequested = nil
        return
    end
    lastEvent = event
    if event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" then
        wipe(found)
        AddResults(C_AuctionHouse.GetBrowseResults())
    elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" then
        AddResults(payload)
    elseif event:find("^COMMODITY") then
        local listings, complete = ReadCommodityListings(payload)
        ShowMaterial(payload, listings, complete)
    elseif payload and payload.itemID then
        local listings, complete = ReadItemListings(payload)
        ShowMaterial(payload.itemID, listings, complete)
    end
end)

JA.OnConversionsChanged(function()
    if panel and panel:IsShown() then Render() end
end)

-- Pressing buy reveals the quantity even if the window belongs to another addon.
hooksecurefunc(C_AuctionHouse, "StartCommoditiesPurchase", function(material, quantity)
    lastRequested = { material = material, quantity = quantity }
end)
events:RegisterEvent("COMMODITY_PURCHASE_SUCCEEDED")

-- Helps find out what is wrong when the panel does not show up.
SLASH_CALCULADORACOMPRA1 = "/compra"
SlashCmdList["CALCULADORACOMPRA"] = function()
    JA.Print(("calculadora: último aviso %s, objeto %s, lotes %d, cantidad %s, fabricas %s, panel %s"):format(lastEvent,
        tostring(current and current.material), current and #current.listings or 0, tostring(current and current.quantity),
        tostring(current and JA.ChosenResult(current.material)), panel and (panel:IsVisible() and "visible" or "oculto") or "sin crear"))
end
