-- Correo Con Hueco
-- El botón "Abrir todo" del buzón llena la bolsa entera, y con la bolsa llena no
-- se puede fabricar. Con esto deja siempre un hueco: cuando solo queda uno, sigue
-- cogiendo el oro y lo que quepa en montones que ya tienes, y deja el resto.
-- Coger las cosas a mano funciona como siempre.

local JA = JuansAddons

local HUECOS = 1
local ULTIMA_NORMAL = NUM_BAG_SLOTS or 4
local COMPONENTES = ULTIMA_NORMAL + 1 -- la bolsa de componentes

local dejados = false

local function Libres(primera, ultima)
    local libres = 0
    for bolsa = primera, ultima do
        libres = libres + (C_Container.GetContainerNumFreeSlots(bolsa) or 0)
    end
    return libres
end

-- ¿Cabe entero en los montones empezados de ese objeto?
local function CabeEnMontones(itemID, cantidad)
    local maximo = select(8, C_Item.GetItemInfo(itemID))
    if not maximo then return false end
    local sitio = 0
    for bolsa = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS or ULTIMA_NORMAL do
        for hueco = 1, C_Container.GetContainerNumSlots(bolsa) do
            local info = C_Container.GetContainerItemInfo(bolsa, hueco)
            if info and info.itemID == itemID then
                sitio = sitio + maximo - (info.stackCount or 1)
            end
        end
    end
    return sitio >= cantidad
end

local function HayQueDejarlo(carta, adjunto)
    if Libres(0, ULTIMA_NORMAL) > HUECOS then return false end
    if C_Mail.HasInboxMoney(carta) or not HasInboxItem(carta, adjunto) then return false end
    local _, itemID, _, cantidad = GetInboxItem(carta, adjunto)
    if not itemID then return false end
    if CabeEnMontones(itemID, cantidad or 1) then return false end
    local esComponente = select(17, C_Item.GetItemInfo(itemID))
    return not (esComponente and Libres(COMPONENTES, COMPONENTES) > 0)
end

local eventos = CreateFrame("Frame")
eventos:RegisterEvent("PLAYER_LOGIN")
eventos:SetScript("OnEvent", function()
    local boton = OpenAllMail
    if not boton or not boton.ShouldSkipCurrentAttachment then return end

    local original = boton.ShouldSkipCurrentAttachment
    boton.ShouldSkipCurrentAttachment = function(self)
        if original(self) then return true end
        if HayQueDejarlo(self.mailIndex, self.attachmentIndex) then
            dejados = true
            return true
        end
        return false
    end

    hooksecurefunc(boton, "StopOpening", function()
        if dejados then
            dejados = false
            JA.Mensaje("he dejado " .. HUECOS .. " hueco libre; quedan cosas en el correo.")
        end
    end)
end)
