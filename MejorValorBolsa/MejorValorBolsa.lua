-- Mejor Valor Bolsa (best bag value)
-- Adds up, stack by stack, whichever pays more: the vendor or the auction house
-- after the cut (Auctionator prices). Soulbound and grey items use the vendor
-- price. Read only: it never sells, moves or deletes anything.

local JA = JuansAddons
local LAST_BAG = NUM_TOTAL_EQUIPPED_BAG_SLOTS or 4

local buttons = {} -- [window] = button with the value
local value = 0
local MAX_ALMOST = 3 -- recipes shown under "Te falta poco"
local bagValue = { missing = true, betterRaw = {}, batches = {}, almost = {} } -- what JA.BagValue returned last time
local pending = false
local events = CreateFrame("Frame")
local Refresh

-- ----------------------------------------------------------------------------
-- CALCULATION
-- ----------------------------------------------------------------------------

local function Calculate()
    local stacks = {}
    for bag = 0, LAST_BAG do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            stacks[#stacks + 1] = C_Container.GetContainerItemInfo(bag, slot)
        end
    end
    bagValue = JA.BagValue(stacks)
    return math.floor(bagValue.total)
end

-- ----------------------------------------------------------------------------
-- ADVENTURE: one click on the value starts it, another one ends it
-- MejorValorBolsaAventura = { start = bags + gold at the start, seconds = time played }
-- ----------------------------------------------------------------------------

local clock -- GetTime() from which elapsed time still has to be added

local function Adventure()
    local a = MejorValorBolsaAventura
    return type(a) == "table" and a.start and a or nil
end

local function AddElapsedTime()
    local a = Adventure()
    if a and clock then
        a.seconds = a.seconds + GetTime() - clock
        clock = GetTime()
    end
end

local function Earned()
    return value + GetMoney() - Adventure().start
end

local function SignedMoney(copper, formatter)
    local color = copper < 0 and "|cffff6060-" or "|cff40ff40+"
    return color .. "|r" .. formatter(math.abs(copper))
end

local function FullMoney(copper)
    return GetMoneyString(math.floor(copper), true)
end

local function FormatDuration(seconds)
    local minutes = math.floor(seconds / 60)
    if minutes < 60 then return minutes .. " min" end
    return ("%d h %d min"):format(math.floor(minutes / 60), minutes % 60)
end

-- Under 5 minutes the gold per hour is meaningless.
local function PerHour()
    local seconds = Adventure().seconds
    return seconds >= 300 and Earned() * 3600 / seconds or nil
end

local function ToggleAdventure()
    Refresh()
    if bagValue.missing then
        print("Mejor Valor Bolsa: el juego aún está cargando tus objetos, prueba en unos segundos.")
        return
    end
    if Adventure() then
        AddElapsedTime()
        local earned, hourly = Earned(), PerHour()
        print(("Aventura terminada: %s en %s%s."):format(SignedMoney(earned, FullMoney),
            FormatDuration(Adventure().seconds), hourly and " (" .. SignedMoney(hourly, FullMoney) .. " por hora)" or ""))
        MejorValorBolsaAventura = {}
    else
        MejorValorBolsaAventura = { start = value + GetMoney(), seconds = 0 }
        clock = GetTime()
        print("¡Empieza la aventura! Haz clic otra vez en la cifra cuando termines.")
    end
    Refresh()
end

-- ----------------------------------------------------------------------------
-- YOUR AUCTIONS
-- The game only shows them while the auction house is open: keep the last ones seen.
-- MejorValorBolsaSubastas = { active, sold (already after the cut), n, seenAt }
-- ----------------------------------------------------------------------------

local SOLD = (Enum and Enum.AuctionStatus and Enum.AuctionStatus.Sold) or 1
local MAIL_MONEY_DELAY = 5 -- seconds between opening the mail and the gold arriving
local auctionHouseOpen = false
local queryPending = false
local mailMoneyUntil = 0
local previousGold

local function Auctions()
    local s = MejorValorBolsaSubastas
    return type(s) == "table" and s.seenAt and s or nil
end

-- The same figures as the tooltip, at the top of the auction house's Auctions tab.
local auctionsText
local function UpdateAuctionsText()
    local frame = AuctionHouseFrame and AuctionHouseFrame.AuctionsFrame
    local s = Auctions()
    if not frame or not s then return end
    if not auctionsText then
        auctionsText = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        if frame.BidsTab then
            auctionsText:SetPoint("LEFT", frame.BidsTab, "RIGHT", 16, 0)
        else
            auctionsText:SetPoint("TOPLEFT", 260, -8)
        end
    end
    auctionsText:SetText(("|cffffd100En subasta (%d):|r %s   |cffffd100Vendido, por cobrar:|r %s"):format(
        s.n, FullMoney(s.active), FullMoney(s.sold)))
    auctionsText:SetShown(JA.IsFeatureEnabled("MejorValorBolsa"))
end

local function ReadAuctions()
    if not auctionHouseOpen then return end
    local active, sold, n = 0, 0, 0
    for i = 1, C_AuctionHouse.GetNumOwnedAuctions() do
        local info = C_AuctionHouse.GetOwnedAuctionInfo(i)
        if info then
            if info.status == SOLD then
                -- Sold auctions come with the total the buyer paid.
                sold = sold + JA.AfterCut(info.bidAmount or info.buyoutAmount or 0)
            else
                -- Active auctions come with the price of a single unit.
                local unit = info.buyoutAmount or info.bidAmount or 0
                active, n = active + JA.AfterCut(unit * (info.quantity or 1)), n + 1
            end
        end
    end
    MejorValorBolsaSubastas = { active = active, sold = sold, n = n, seenAt = GetServerTime() }
    UpdateAuctionsText()
end

local function QueryAuctions(retries)
    if not auctionHouseOpen then
        queryPending = false
    elseif C_AuctionHouse.IsThrottledMessageSystemReady() then
        queryPending = false
        C_AuctionHouse.QueryOwnedAuctions({})
    elseif retries > 0 then
        C_Timer.After(1, function() QueryAuctions(retries - 1) end)
    else
        queryPending = false
    end
end

-- Several listings in a row trigger a single query.
local function RequestAuctions()
    if not queryPending then
        queryPending = true
        C_Timer.After(1.5, function() QueryAuctions(15) end)
    end
end

-- Once a sale is collected from the mailbox, that gold is no longer in auctions.
local function OnMailTaken(index)
    if GetInboxInvoiceInfo(index) == "seller" then
        mailMoneyUntil = GetTime() + MAIL_MONEY_DELAY
    end
end

local function OnMoneyChanged()
    local gold = GetMoney()
    local s = Auctions()
    local gained = gold - (previousGold or gold)
    previousGold = gold
    if s and gained > 0 and GetTime() <= mailMoneyUntil then
        local fromSold = math.min(gained, s.sold)
        s.sold = s.sold - fromSold
        s.active = math.max(s.active - (gained - fromSold), 0)
    end
end

local function TimeAgo(timestamp)
    local minutes = math.floor((GetServerTime() - timestamp) / 60)
    if minutes < 1 then return "ahora mismo" end
    if minutes < 60 then return "hace " .. minutes .. " min" end
    if minutes < 1440 then return "hace " .. math.floor(minutes / 60) .. " h" end
    return "hace " .. math.floor(minutes / 1440) .. " d"
end

-- ----------------------------------------------------------------------------
-- VALUE IN THE BAG WINDOW
-- ----------------------------------------------------------------------------

-- From 1 gold up, copper is just noise.
local function ShortMoney(copper)
    if copper >= 10000 then copper = copper - copper % 100 end
    return GetMoneyString(copper, true)
end

local function OnEnter(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOPLEFT")
    GameTooltip:AddLine("Lo que vale lo que llevas")
    GameTooltip:AddDoubleLine("Bolsas", FullMoney(value), 1, 0.82, 0, 1, 1, 1)
    GameTooltip:AddDoubleLine("Oro", FullMoney(GetMoney()), 1, 0.82, 0, 1, 1, 1)
    local mail = JA.MailValue()
    local mailTotal = mail and mail.total or 0
    if mail then
        GameTooltip:AddDoubleLine("En el correo" .. (mail.missing and " (cargando)" or ""),
            FullMoney(mailTotal) .. (mail.more and " o más" or ""), 1, 0.82, 0, 1, 1, 1)
    end
    local s = Auctions()
    if s then
        GameTooltip:AddDoubleLine(("En subasta (%d)"):format(s.n), FullMoney(s.active), 1, 0.82, 0, 1, 1, 1)
        if s.sold > 0 then
            GameTooltip:AddDoubleLine("Vendido, por cobrar", FullMoney(s.sold), 1, 0.82, 0, 1, 1, 1)
        end
        GameTooltip:AddDoubleLine(s.active > 0 and "Total (si se vende todo)" or "Total",
            FullMoney(value + GetMoney() + mailTotal + s.active + s.sold), 0.25, 1, 0.25, 0.25, 1, 0.25)
        GameTooltip:AddLine("Subastas vistas " .. TimeAgo(s.seenAt), 0.7, 0.7, 0.7)
    else
        GameTooltip:AddDoubleLine("Total", FullMoney(value + GetMoney() + mailTotal), 0.25, 1, 0.25, 0.25, 1, 0.25)
        GameTooltip:AddLine("Abre la subasta para contar lo que tienes puesto", 0.7, 0.7, 0.7)
    end
    if bagValue.hasCrafted or #bagValue.batches > 0 then
        GameTooltip:AddLine("Los materiales cuentan ya fabricados", 0.7, 0.7, 0.7)
    end
    for _, batch in ipairs(bagValue.batches) do
        GameTooltip:AddDoubleLine(("  %s x%d"):format(JA.ItemName(batch.result), batch.count), FullMoney(batch.value),
            0.7, 0.7, 0.7, 1, 1, 1)
    end
    if #bagValue.almost > 0 then
        GameTooltip:AddLine("Te falta poco (comprándolo en la subasta):", 0.5, 0.8, 1)
        for i = 1, math.min(#bagValue.almost, MAX_ALMOST) do
            local recipe = bagValue.almost[i]
            GameTooltip:AddDoubleLine(("  %s para %d %s"):format(JA.ReagentsText(recipe.missing), recipe.count,
                JA.ItemName(recipe.result)), SignedMoney(recipe.gain, FullMoney), 1, 1, 1, 1, 1, 1)
        end
    end
    if next(bagValue.betterRaw) then
        GameTooltip:AddLine("Ahora mismo se venden mejor sin fabricar:", 1, 0.5, 0.25)
        for itemID, difference in pairs(bagValue.betterRaw) do
            GameTooltip:AddDoubleLine("  " .. JA.ItemName(itemID), "+" .. FullMoney(difference), 1, 0.5, 0.25, 1, 1, 1)
        end
    end
    if not JA.Auctionator() then
        GameTooltip:AddLine("Sin Auctionator: solo precios de vendedor", 1, 0.4, 0.4)
    end
    GameTooltip:AddLine(" ")
    if Adventure() then
        AddElapsedTime()
        local hourly = PerHour()
        GameTooltip:AddLine("Aventura en curso")
        GameTooltip:AddDoubleLine("Ganado", SignedMoney(Earned(), FullMoney), 1, 0.82, 0, 1, 1, 1)
        GameTooltip:AddDoubleLine("Tiempo", FormatDuration(Adventure().seconds), 1, 0.82, 0, 1, 1, 1)
        if hourly then
            GameTooltip:AddDoubleLine("Por hora", SignedMoney(hourly, FullMoney), 1, 0.82, 0, 1, 1, 1)
        end
        GameTooltip:AddLine("Clic: terminar la aventura", 0.5, 0.8, 1)
    else
        GameTooltip:AddLine("Clic: empezar una aventura", 0.5, 0.8, 1)
    end
    GameTooltip:AddLine("Clic derecho: qué fabricas con cada material", 0.5, 0.8, 1)
    GameTooltip:Show()
end

local function CreateButton(name, parent)
    local button = CreateFrame("Button", name, parent)
    button:SetSize(80, 14)
    button.text = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    button.text:SetPoint("LEFT")
    button:SetScript("OnEnter", OnEnter)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:SetScript("OnClick", function(self, mouseButton)
        if mouseButton == "RightButton" then
            JA.OpenWindow("recipes")
            return
        end
        ToggleAdventure()
        OnEnter(self)
    end)
    return button
end

local function AttachToBags()
    -- The Menos Valor button sits to the left of the value.
    local margin = C_AddOns.IsAddOnLoaded("MenosValor") and 25 or 8
    for _, bag in ipairs(JA.BagWindows()) do
        if not buttons[bag.window] then
            local button = CreateButton(nil, bag.window)
            button:SetPoint("LEFT", bag.money, "LEFT", margin, 0)
            button:SetFrameLevel(bag.money:GetFrameLevel() + 1)
            buttons[bag.window] = button
        end
    end
    -- Without Blizzard's bags: a floating value that can be dragged.
    if next(buttons) == nil then
        local button = CreateButton("MejorValorBolsaFloating", UIParent)
        button:SetPoint("CENTER", UIParent, "CENTER", 0, -190)
        button:SetMovable(true)
        button:SetClampedToScreen(true)
        button:RegisterForDrag("LeftButton")
        button:SetScript("OnDragStart", button.StartMoving)
        button:SetScript("OnDragStop", button.StopMovingOrSizing)
        buttons[UIParent] = button
    end
end

function Refresh()
    pending = false
    value = Calculate()
    local text = "|cffffd100Vale:|r " .. ShortMoney(value)
    if Adventure() then
        text = text .. "  " .. SignedMoney(Earned(), ShortMoney)
    end
    for _, button in pairs(buttons) do
        button:SetShown(JA.IsFeatureEnabled("MejorValorBolsa"))
        button.text:SetText(text)
        button:SetWidth(math.max(button.text:GetStringWidth(), 20))
    end
end

-- Several events in a row (looting, selling) trigger a single calculation.
local function RequestRefresh()
    if not pending then
        pending = true
        C_Timer.After(0.2, Refresh)
    end
end

-- ----------------------------------------------------------------------------
-- STARTUP
-- ----------------------------------------------------------------------------

local function Initialize()
    MejorValorBolsaAventura = MejorValorBolsaAventura or {}
    -- Data saved up to 3.6.0.
    JA.RenameKeys(MejorValorBolsaAventura, { inicio = "start", segundos = "seconds" })
    if type(MejorValorBolsaSubastas) == "table" then
        JA.RenameKeys(MejorValorBolsaSubastas, { activas = "active", vendidas = "sold", visto = "seenAt" })
    end
    clock = GetTime()
    AttachToBags()
    -- Changing a conversion changes the value, but that is not money earned.
    JA.OnConversionsChanged(function()
        local before = value
        Refresh()
        if Adventure() then Adventure().start = Adventure().start + value - before end
    end)
    JA.OnFeatureToggled("MejorValorBolsa", function()
        Refresh()
        UpdateAuctionsText()
    end)
    local api = JA.Auctionator()
    if api and api.RegisterForDBUpdate then
        pcall(api.RegisterForDBUpdate, "MejorValorBolsa", RequestRefresh) -- after an auction house scan
    end
    events:RegisterEvent("PLAYER_ENTERING_WORLD")
    events:RegisterEvent("BAG_UPDATE_DELAYED")
    events:RegisterEvent("PLAYER_MONEY")
    events:RegisterEvent("PLAYER_LOGOUT")
    events:RegisterEvent("AUCTION_HOUSE_SHOW")
    events:RegisterEvent("AUCTION_HOUSE_CLOSED")
    events:RegisterEvent("AUCTION_HOUSE_AUCTION_CREATED")
    events:RegisterEvent("AUCTION_CANCELED")
    events:RegisterEvent("OWNED_AUCTIONS_UPDATED")
    previousGold = GetMoney()
    for _, name in ipairs({ "TakeInboxMoney", "AutoLootMailItem" }) do
        if type(_G[name]) == "function" then hooksecurefunc(name, OnMailTaken) end
    end
    events:RegisterEvent("GET_ITEM_INFO_RECEIVED")
    RequestRefresh()
end

events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        Initialize()
    elseif event == "PLAYER_LOGOUT" then
        AddElapsedTime()
    elseif event == "AUCTION_HOUSE_SHOW" then
        auctionHouseOpen = true
        UpdateAuctionsText()
        RequestAuctions()
    elseif event == "AUCTION_HOUSE_CLOSED" then
        auctionHouseOpen = false
    elseif event == "AUCTION_HOUSE_AUCTION_CREATED" or event == "AUCTION_CANCELED" then
        RequestAuctions()
    elseif event == "OWNED_AUCTIONS_UPDATED" then
        ReadAuctions()
    elseif event == "PLAYER_MONEY" then
        OnMoneyChanged()
        RequestRefresh()
    elseif event ~= "GET_ITEM_INFO_RECEIVED" or bagValue.missing then
        RequestRefresh()
    end
end)
