-- Historial de Materiales: tracks what you buy, sell and gather.

local _, H = ...

local MERCHANT = Enum.PlayerInteractionType.Merchant
local MONEY_TIMEOUT = 5 -- seconds the gold may take to arrive

-- ----------------------------------------------------------------------------
-- AUCTION HOUSE PURCHASES
-- ----------------------------------------------------------------------------

local quotedTotal -- last total quoted by the auction house
local purchase -- { material, n, cost } waiting to be completed

hooksecurefunc(C_AuctionHouse, "StartCommoditiesPurchase", function() quotedTotal = nil end)
hooksecurefunc(C_AuctionHouse, "ConfirmCommoditiesPurchase", function(itemID, n)
    purchase = quotedTotal and JuansAddons.IsMaterial(itemID) and { material = itemID, n = n, cost = quotedTotal } or nil
end)

-- ----------------------------------------------------------------------------
-- VENDOR SALES
-- ----------------------------------------------------------------------------

local merchantOpen = false
local pendingSales = {} -- [stack GUID] = { bag, slot, itemID, n, income }
local onCursor -- last thing picked up from the bags
local pendingBuybacks = {} -- { { itemID, n, price, expires }, ... }

local function StackGUID(bag, slot)
    local location = ItemLocation:CreateFromBagAndSlot(bag, slot)
    return C_Item.DoesItemExist(location) and C_Item.GetItemGUID(location) or nil
end

local function ReadStack(bag, slot)
    local info = C_Container.GetContainerItemInfo(bag, slot)
    if not info or info.hasNoValue or not H.IsTracked(info.itemID) then return nil end
    local price = select(11, C_Item.GetItemInfo(info.itemID)) or 0
    local n = info.stackCount or 1
    return { id = StackGUID(bag, slot), bag = bag, slot = slot, itemID = info.itemID, n = n, income = price * n }
end

local function QueueSale(stack)
    if merchantOpen and stack and stack.id then pendingSales[stack.id] = stack end
end

-- A sale counts once the stack is gone from its slot.
local function CheckPendingSales()
    for id, m in pairs(pendingSales) do
        if StackGUID(m.bag, m.slot) ~= id then
            pendingSales[id] = nil
            H.RecordSale(m.itemID, m.n, m.income, "vendor")
        end
    end
end

hooksecurefunc(C_Container, "UseContainerItem", function(bag, slot)
    if merchantOpen then QueueSale(ReadStack(bag, slot)) end
end)
hooksecurefunc(C_Container, "PickupContainerItem", function(bag, slot)
    onCursor = merchantOpen and ReadStack(bag, slot) or nil
end)
local function OnCursorSale()
    QueueSale(onCursor)
    onCursor = nil
end
hooksecurefunc("PickupMerchantItem", OnCursorSale)
hooksecurefunc("SellCursorItem", OnCursorSale)

hooksecurefunc("BuybackItem", function(index)
    local _, _, price, n = GetBuybackItemInfo(index)
    local link = GetBuybackItemLink(index)
    local itemID = link and C_Item.GetItemInfoInstant(link)
    if itemID and price and n and H.IsTracked(itemID) then
        pendingBuybacks[#pendingBuybacks + 1] = { itemID = itemID, n = n, price = price, expires = GetTime() + MONEY_TIMEOUT }
    end
end)

-- ----------------------------------------------------------------------------
-- AUCTION HOUSE SALES
-- ----------------------------------------------------------------------------

local mailSale -- { itemID, n, income, money, expires } waiting for the gold to arrive

-- The invoice only has the name, so look it up among the tracked items.
local function FindByName(name)
    for _, items in ipairs({ JuansAddons.Materials(), JuansAddons.Results() }) do
        for _, itemID in ipairs(items) do
            if C_Item.GetItemNameByID(itemID) == name then return itemID end
        end
    end
end

local function OnMailMoneyTaken(index)
    local invoiceType, name, _, gross, _, _, cut, _, _, _, n = GetInboxInvoiceInfo(index)
    local money = select(5, GetInboxHeaderInfo(index)) or 0
    if invoiceType ~= "seller" or money <= 0 then return end
    local itemID = FindByName(name)
    mailSale = itemID and { itemID = itemID, n = math.max(n or 1, 1), income = gross - (cut or 0),
        money = money, expires = GetTime() + MONEY_TIMEOUT } or nil
end

for _, name in ipairs({ "TakeInboxMoney", "AutoLootMailItem" }) do
    if type(_G[name]) == "function" then hooksecurefunc(name, OnMailMoneyTaken) end
end

-- Gold coming in or going out confirms mail sales and buybacks.
local gold
local function OnMoneyChanged()
    local now = GetMoney()
    local change = now - (gold or now)
    gold = now
    if mailSale and change > 0 and change >= mailSale.money then
        if GetTime() <= mailSale.expires then H.RecordSale(mailSale.itemID, mailSale.n, mailSale.income, "auction") end
        mailSale = nil
    end
    for i = #pendingBuybacks, 1, -1 do
        local r = pendingBuybacks[i]
        if GetTime() > r.expires then
            table.remove(pendingBuybacks, i)
        elseif change == -r.price then
            table.remove(pendingBuybacks, i)
            H.RecordBuyback(r.itemID, r.n)
            change = 0
        end
    end
end

-- ----------------------------------------------------------------------------
-- GATHERED MATERIALS AND INITIAL STOCK
-- ----------------------------------------------------------------------------

-- Turns "You receive loot: %s x%d." into a pattern that captures link and count.
local function ToPattern(fmt)
    fmt = fmt:gsub("%%%d%$", "%%"):gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1")
    return "^" .. fmt:gsub("%%s", "(.+)"):gsub("%%d", "(%%d+)") .. "$"
end
local LOOT_MULTIPLE, LOOT_SINGLE = ToPattern(LOOT_ITEM_SELF_MULTIPLE), ToPattern(LOOT_ITEM_SELF)

local function OnLoot(text)
    if issecretvalue and issecretvalue(text) then return end
    local link, n = text:match(LOOT_MULTIPLE)
    if not link then link, n = text:match(LOOT_SINGLE), 1 end
    local itemID = link and tonumber(link:match("item:(%d+)"))
    if itemID and JuansAddons.IsMaterial(itemID) then H.RecordFree(itemID, tonumber(n)) end
end

-- The first time a material is tracked, whatever you already carry has no cost.
-- What is already crafted counts as the material it came from.
local function RecordInitialStock()
    if not H.IsRecording() then return end
    local initialStock = H.DB().initialStock
    local new = {}
    for _, material in ipairs(JuansAddons.Materials()) do
        if not initialStock[material] then new[#new + 1] = material end
    end
    -- A bar that was already counted as ore is not counted again.
    local counted = {}
    for _, material in ipairs(new) do
        local recipe = JuansAddons.Recipe(material)
        local ore = recipe and next(recipe.reagents)
        counted[material] = ore and next(recipe.reagents, ore) == nil and initialStock[ore]
    end
    for _, material in ipairs(new) do
        initialStock[material] = true
        if not counted[material] then
            local n = C_Item.GetItemCount(material, true) or 0
            for _, option in ipairs(JuansAddons.Options(material)) do
                if option.enabled and #option.others == 0 and not JuansAddons.IsMaterial(option.result) then
                    n = n + (C_Item.GetItemCount(option.result, true) or 0) * option.uses / option.makes
                end
            end
            H.RecordFree(material, n, true)
        end
    end
end

-- Same for whatever was already listed at the auction house.
local function RecordInitialAuctions()
    local db = H.DB()
    if db.initialAuctions or not H.IsRecording() or C_AuctionHouse.GetNumOwnedAuctions() == 0 then return end
    db.initialAuctions = true
    for i = 1, C_AuctionHouse.GetNumOwnedAuctions() do
        local info = C_AuctionHouse.GetOwnedAuctionInfo(i)
        if info and H.IsTracked(info.itemKey.itemID) then
            H.RecordFreeItem(info.itemKey.itemID, info.quantity or 0)
        end
    end
end

-- ----------------------------------------------------------------------------

local events = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_LOGIN", "PLAYER_MONEY", "CHAT_MSG_LOOT", "BAG_UPDATE_DELAYED", "MERCHANT_UPDATE",
    "PLAYER_INTERACTION_MANAGER_FRAME_SHOW", "PLAYER_INTERACTION_MANAGER_FRAME_HIDE", "OWNED_AUCTIONS_UPDATED",
    "COMMODITY_PRICE_UPDATED", "COMMODITY_PURCHASE_SUCCEEDED", "COMMODITY_PURCHASE_FAILED" }) do
    events:RegisterEvent(event)
end
events:SetScript("OnEvent", function(_, event, a, b)
    if event == "PLAYER_LOGIN" then
        gold = GetMoney()
        C_Timer.After(3, function() -- bags take a moment to be ready
            RecordInitialStock()
            JuansAddons.OnRecipesLearned(RecordInitialStock)
            JuansAddons.OnFeatureToggled("HistorialMateriales", RecordInitialStock)
        end)
    elseif event == "PLAYER_MONEY" then
        OnMoneyChanged()
    elseif event == "CHAT_MSG_LOOT" then
        OnLoot(a)
    elseif event == "BAG_UPDATE_DELAYED" or event == "MERCHANT_UPDATE" then
        CheckPendingSales()
    elseif event == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" then
        if a == MERCHANT then
            wipe(pendingSales)
            merchantOpen = true
        end
    elseif event == "PLAYER_INTERACTION_MANAGER_FRAME_HIDE" then
        -- The last sale may be confirmed after the window is closed.
        if a == MERCHANT then merchantOpen = false end
    elseif event == "OWNED_AUCTIONS_UPDATED" then
        RecordInitialAuctions()
    elseif event == "COMMODITY_PRICE_UPDATED" then
        quotedTotal = b
    elseif event == "COMMODITY_PURCHASE_SUCCEEDED" then
        if purchase then H.RecordPurchase(purchase.material, purchase.n, purchase.cost) end
        purchase = nil
    elseif event == "COMMODITY_PURCHASE_FAILED" then
        purchase = nil
    end
end)
