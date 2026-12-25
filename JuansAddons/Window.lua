-- The main window, opened with /juan. Each addon adds its own tab.

local JA = JuansAddons

local WIDTH, HEIGHT = 800, 480
local TAB_WIDTH, TAB_HEIGHT = 110, 24
JA.CONTENT_WIDTH = WIDTH - 32

local window
local tabs = {} -- { { key, label, order, create, render, button, frame }, ... }
local active -- key of the visible tab

-- `create(frame)` builds the contents once; `render(frame)` updates them every time.
function JA.AddTab(key, label, order, create, render)
    tabs[#tabs + 1] = { key = key, label = label, order = order, create = create, render = render }
    table.sort(tabs, function(a, b) return a.order < b.order end)
end

local function CreateWindow()
    window = CreateFrame("Frame", "JuansAddonsWindow", UIParent, "BackdropTemplate")
    window:Hide()
    window:SetSize(WIDTH, HEIGHT)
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
    table.insert(UISpecialFrames, "JuansAddonsWindow") -- closes with Escape

    local title = window:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -14)
    title:SetText("Juan's Addons")
    local closeButton = CreateFrame("Button", nil, window, "UIPanelCloseButton")
    closeButton:SetPoint("TOPRIGHT", 0, 0)
end

local function CreateTab(tab)
    tab.button = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
    tab.button:SetSize(TAB_WIDTH, TAB_HEIGHT)
    tab.button:SetText(tab.label)
    tab.button:SetScript("OnClick", function() JA.ShowTab(tab.key) end)
    tab.frame = CreateFrame("Frame", nil, window)
    tab.frame:SetPoint("TOPLEFT", 16, -76)
    tab.frame:SetPoint("BOTTOMRIGHT", -16, 14)
    tab.create(tab.frame)
end

function JA.ShowTab(key)
    active = key
    local x = 16
    for _, tab in ipairs(tabs) do
        if not tab.button then CreateTab(tab) end
        tab.button:ClearAllPoints()
        tab.button:SetPoint("TOPLEFT", x, -42)
        x = x + TAB_WIDTH + 4
        tab.button:SetEnabled(tab.key ~= key)
        tab.frame:SetShown(tab.key == key)
        if tab.key == key then tab.render(tab.frame) end
    end
end

-- Updates a tab if it is on screen.
function JA.RefreshTab(key)
    if window and window:IsShown() and active == key then JA.ShowTab(key) end
end

-- Opens on a tab, or on the last one used.
function JA.OpenWindow(key)
    if not window then CreateWindow() end
    window:Show()
    JA.ShowTab(key or active or tabs[1].key)
end

-- Closes the window if that tab is already on screen.
function JA.ToggleWindow(key)
    if window and window:IsShown() and (not key or key == active) then
        window:Hide()
    else
        JA.OpenWindow(key)
    end
end

-- A scrolling list that reuses its rows. `createRow(parent)` returns a row and
-- `fillRow(row, line)` writes one of the lines given to list:SetLines(lines).
-- `width` leaves room for the scroll bar on its right; by default, the whole tab.
function JA.CreateList(parent, rowHeight, createRow, fillRow, width)
    width = width or JA.CONTENT_WIDTH - 24
    local scroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
    local list = { scroll = scroll, rows = {} }
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(width, 1)
    scroll:SetScrollChild(content)

    function list:SetLines(lines)
        for i, line in ipairs(lines) do
            local row = self.rows[i]
            if not row then
                row = createRow(content)
                row:SetSize(width, rowHeight)
                row:SetPoint("TOPLEFT", 0, -(i - 1) * rowHeight)
                self.rows[i] = row
            end
            fillRow(row, line)
            row:Show()
        end
        for i = #lines + 1, #self.rows do self.rows[i]:Hide() end
        content:SetHeight(math.max(#lines * rowHeight, 1))
    end
    return list
end

-- A line of text inside a row or a tab.
function JA.CreateText(parent, font, x, y, width)
    local text = parent:CreateFontString(nil, "ARTWORK", font)
    if y then text:SetPoint("TOPLEFT", x, y) else text:SetPoint("LEFT", x, 0) end
    if width then text:SetWidth(width) end
    text:SetJustifyH("LEFT")
    return text
end

-- An item name, asking the game for it if it has not been loaded yet.
function JA.ItemName(itemID)
    local name = C_Item.GetItemNameByID(itemID)
    if not name then C_Item.RequestLoadItemDataByID(itemID) end
    return name or "..."
end

-- "+40c" in green or "-10c" in orange.
function JA.SignedMoney(copper)
    if copper >= 0 then return "|cff40ff40+" .. JA.FormatMoney(copper) .. "|r" end
    return "|cffff8040-" .. JA.FormatMoney(-copper) .. "|r"
end

-- Item names and prices arrive gradually: render the open tab once per batch.
local pending = false
local events = CreateFrame("Frame")
events:RegisterEvent("GET_ITEM_INFO_RECEIVED")
events:SetScript("OnEvent", function()
    if pending or not (window and window:IsShown()) then return end
    pending = true
    C_Timer.After(0.3, function()
        pending = false
        if active then JA.RefreshTab(active) end
    end)
end)

SLASH_JUANSADDONS1 = "/juan"
SlashCmdList["JUANSADDONS"] = function() JA.ToggleWindow() end

-- The game's own options only have a button that opens the window.
local panel = CreateFrame("Frame")
panel:Hide()
local open = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
open:SetPoint("TOPLEFT", 16, -16)
open:SetSize(200, 26)
open:SetText("Abrir Juan's Addons")
open:SetScript("OnClick", function() JA.OpenWindow() end)
Settings.RegisterAddOnCategory(Settings.RegisterCanvasLayoutCategory(panel, "Juan's Addons"))
