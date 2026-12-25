-- Dónde Vender (where to sell)
-- Marks the icons in Auctionator's Selling tab with the most profitable option:
--   coin        the vendor
--   auctioneer  the auction house
--   anvil       crafting something with it and selling that
--   ?           no auction price to compare with
-- While the auction house is open, the tooltip of any item shows the prices.

local ADDON_NAME = ...
local JA = JuansAddons

local ICON_VENDOR = "Interface\\MoneyFrame\\UI-GoldIcon"
local ICON_AUCTION = "Interface\\Minimap\\Tracking\\Auctioneer"
local ICON_CRAFT = "Interface\\Icons\\Trade_BlackSmithing"
local ICON_UNKNOWN = "Interface\\Icons\\INV_Misc_QuestionMark"

-- The auction has to pay at least 20% more than the vendor: for less than that the
-- deposit, the wait and the risk of not selling are not worth it.
local AUCTION_ADVANTAGE = 1.2

local buttons = setmetatable({}, { __mode = "k" }) -- [button] = { itemID, link, marker }

-- The mark for an item and the line that explains it. No mark means the game has
-- not loaded the data yet.
local function Advice(itemID, link)
    local vendor = select(11, C_Item.GetItemInfo(itemID))
    if not vendor then
        C_Item.RequestLoadItemDataByID(itemID)
        return nil
    end
    -- Nobody buys grey items, whatever price somebody lists them at.
    if select(3, C_Item.GetItemInfo(itemID)) == JA.POOR_QUALITY then
        return ICON_VENDOR, ("Es gris, al vendedor: %s"):format(JA.FormatMoney(vendor))
    end
    local auction = JA.AuctionPrice(link, itemID) * (1 - JA.AUCTION_CUT)

    local note = ""
    local conversion = JA.Conversion(itemID)
    if conversion then
        local crafted = conversion.value
        if not crafted then return nil end
        local name = C_Item.GetItemNameByID(conversion.result) or "otra cosa"
        if crafted > math.max(vendor, auction) then
            return ICON_CRAFT, ("Mejor fabricar %s: %s (sin fabricar: %s)"):format(name,
                JA.FormatMoney(crafted), JA.FormatMoney(math.max(vendor, auction)))
        elseif conversion.hasPrice then
            note = (". Como %s: %s"):format(name, JA.FormatMoney(crafted))
        else
            note = (". Sin precio de subasta de %s"):format(name)
        end
    end

    if auction <= 0 then
        return ICON_UNKNOWN, ("Sin precio de subasta. Vendedor: %s"):format(JA.FormatMoney(vendor)) .. note
    end
    if auction >= vendor * AUCTION_ADVANTAGE then
        return ICON_AUCTION, ("Mejor en subasta: %s (vendedor: %s)"):format(JA.FormatMoney(auction), JA.FormatMoney(vendor)) .. note
    end
    local nearly = auction > vendor and ", casi igual" or ""
    return ICON_VENDOR, ("Mejor al vendedor: %s (subasta: %s%s)"):format(JA.FormatMoney(vendor), JA.FormatMoney(auction), nearly) .. note
end

-- ----------------------------------------------------------------------------
-- MARKS
-- ----------------------------------------------------------------------------

local retryPending = false
local RenderAll

local function Render(button)
    local data = buttons[button]
    local enabled = JA.IsFeatureEnabled("DondeVender")
    local texture = enabled and data.itemID and Advice(data.itemID, data.link)
    if texture then
        data.marker:SetTexture(texture)
        data.marker:Show()
        return
    end
    data.marker:Hide()
    if enabled and data.itemID and not retryPending and button:IsVisible() then
        retryPending = true
        C_Timer.After(1, RenderAll)
    end
end

function RenderAll()
    retryPending = false
    for button in pairs(buttons) do Render(button) end
end

-- Auctionator reuses the same buttons for different items, so the data is always
-- replaced, even when the button becomes empty.
local function OnItemSet(button, info)
    local data = buttons[button]
    if not data then
        data = { marker = button:CreateTexture(nil, "OVERLAY", nil, 7) }
        data.marker:SetSize(16, 16)
        data.marker:SetPoint("TOPLEFT", 2, -2)
        buttons[button] = data
    end
    data.link = type(info) == "table" and info.itemLink or nil
    data.itemID = type(info) == "table" and info.itemID or nil
    if not data.itemID and data.link then data.itemID = C_Item.GetItemInfoInstant(data.link) end
    Render(button)
end

-- ----------------------------------------------------------------------------
-- TOOLTIP
-- ----------------------------------------------------------------------------

local function OnTooltip(tooltip)
    if not JA.IsFeatureEnabled("DondeVender") then return end
    if tooltip ~= GameTooltip or not (AuctionHouseFrame and AuctionHouseFrame:IsShown()) then return end
    local _, link, itemID = TooltipUtil.GetDisplayedItem(tooltip)
    if not itemID or (issecretvalue and issecretvalue(itemID)) then return end
    local _, text = Advice(itemID, link)
    if text then tooltip:AddLine(text, 1, 0.82, 0, true) end
end

TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, OnTooltip)

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function()
    -- The buttons are created when the auction house opens: hook before that.
    if not (AuctionatorGroupsViewItemMixin and AuctionatorGroupsViewItemMixin.SetItemInfo) then
        JA.Print("Dónde Vender no reconoce esta versión de Auctionator y no marcará nada.")
        return
    end
    hooksecurefunc(AuctionatorGroupsViewItemMixin, "SetItemInfo", OnItemSet)
    JA.OnConversionsChanged(RenderAll)
    JA.OnFeatureToggled("DondeVender", RenderAll)
    local api = JA.Auctionator()
    if api and api.RegisterForDBUpdate then pcall(api.RegisterForDBUpdate, ADDON_NAME, RenderAll) end
end)
