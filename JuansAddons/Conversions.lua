-- Conversions: what you craft with each material.
-- Cloth you are going to turn into bandages is worth what the bandages are worth.
-- Single-material recipes are learned automatically when the profession window
-- opens; the options panel selects which one is used, if any.
--
-- JuansAddonsDB = {
--   recipes = { [material] = { [result] = { uses = 2, makes = 1 } } },
--   chosen  = { [material] = result, or false to sell it raw },
-- }

local JA = JuansAddons

-- Built in: { result, uses, makes, enabled }.
local BUILT_IN = {
    [2770] = { { 2840, 1, 1, true } },                        -- copper ore
    [2771] = { { 3576, 1, 1, true } },                        -- tin ore
    [2775] = { { 2842, 1, 1, true } },                        -- silver ore
    [2772] = { { 3575, 1, 1, true } },                        -- iron ore
    [2776] = { { 3577, 1, 1, true } },                        -- gold ore
    [3858] = { { 3860, 1, 1, true } },                        -- mithril ore
    [7911] = { { 6037, 1, 1, true } },                        -- truesilver ore
    [10620] = { { 12359, 1, 1, true } },                      -- thorium ore
    [4338] = { { 8544, 1, 1, true }, { 8545, 2, 1, false } }, -- mageweave cloth
}

local listeners = {}

-- Data saved up to 3.6.0.
local function Migrate(db)
    JA.RenameKeys(db, { recetas = "recipes", elegidas = "chosen" })
    for _, results in pairs(db.recipes or {}) do
        for _, recipe in pairs(results) do JA.RenameKeys(recipe, { gasta = "uses", saca = "makes" }) end
    end
end

local function DB()
    JuansAddonsDB = JuansAddonsDB or {}
    if JuansAddonsDB.recetas or JuansAddonsDB.elegidas then Migrate(JuansAddonsDB) end
    JuansAddonsDB.recipes = JuansAddonsDB.recipes or {}
    JuansAddonsDB.chosen = JuansAddonsDB.chosen or {}
    return JuansAddonsDB
end

-- Everything a material can be made into: { [result] = { uses, makes } }.
function JA.OptionsFor(material)
    local options = {}
    for _, r in ipairs(BUILT_IN[material] or {}) do
        options[r[1]] = { uses = r[2], makes = r[3] }
    end
    -- Recipes read from the game override the built-in ones.
    for result, recipe in pairs(DB().recipes[material] or {}) do
        options[result] = recipe
    end
    return options
end

function JA.Materials()
    local seen, list = {}, {}
    for _, source in ipairs({ BUILT_IN, DB().recipes }) do
        for material in pairs(source) do
            if not seen[material] then
                seen[material] = true
                list[#list + 1] = material
            end
        end
    end
    return list
end

-- The result chosen for a material, or nil if it is sold raw.
function JA.ChosenResult(material)
    local chosen = DB().chosen[material]
    if chosen == nil then
        for _, r in ipairs(BUILT_IN[material] or {}) do
            if r[4] then return r[1] end
        end
    end
    return chosen or nil
end

function JA.ChooseResult(material, result)
    DB().chosen[material] = result or false
    for _, func in ipairs(listeners) do func() end
end

function JA.OnConversionsChanged(func)
    listeners[#listeners + 1] = func
end

-- { result, uses, makes } or nil.
function JA.Conversion(material)
    local result = JA.ChosenResult(material)
    local recipe = result and JA.OptionsFor(material)[result]
    if not recipe then return nil end
    return { result = result, uses = recipe.uses, makes = recipe.makes }
end

-- ----------------------------------------------------------------------------
-- LEARNING RECIPES FROM THE PROFESSION WINDOW
-- ----------------------------------------------------------------------------

-- Material, result, uses and makes if the recipe takes a single material.
local function SingleMaterialRecipe(id)
    local info = C_TradeSkillUI.GetRecipeInfo(id)
    if not info or not info.learned then return end
    local recipe = C_TradeSkillUI.GetRecipeSchematic(id, false)
    if not recipe or not recipe.outputItemID then return end
    local material, uses
    for _, slot in ipairs(recipe.reagentSlotSchematics) do
        if slot.required then
            local reagent = slot.reagents[1]
            if material or #slot.reagents ~= 1 or not reagent.itemID then return end
            material, uses = reagent.itemID, slot.quantityRequired
        end
    end
    if material and uses > 0 and material ~= recipe.outputItemID then
        return material, recipe.outputItemID, uses, math.max(recipe.quantityMin or 1, 1)
    end
end

local function BelongsToSomeoneElse()
    for _, name in ipairs({ "IsTradeSkillLinked", "IsTradeSkillGuild", "IsNPCCrafting" }) do
        local func = C_TradeSkillUI[name]
        if func and func() then return true end
    end
    return false
end

local function LearnRecipes()
    if BelongsToSomeoneElse() then return end
    local recipes = DB().recipes
    for _, id in ipairs(C_TradeSkillUI.GetAllRecipeIDs() or {}) do
        local ok, material, result, uses, makes = pcall(SingleMaterialRecipe, id)
        if ok and material then
            recipes[material] = recipes[material] or {}
            recipes[material][result] = { uses = uses, makes = makes }
        end
    end
end

local pending = false
local events = CreateFrame("Frame")
events:RegisterEvent("TRADE_SKILL_LIST_UPDATE")
events:SetScript("OnEvent", function()
    if pending then return end
    pending = true
    C_Timer.After(1, function()
        pending = false
        LearnRecipes()
    end)
end)
