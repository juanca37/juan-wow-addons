-- Historial de Materiales: la ventana. Se abre con /historial.

local _, H = ...
local JA = JuansAddons

local ANCHO, ALTO_FILA = 560, 20
local COLUMNAS = { { "Día", 80 }, { "Compraste", 75 }, { "A", 85 }, { "Vendiste", 75 }, { "A", 85 }, { "Ganaste", 110 } }
local VERDE, NARANJA = "|cff40ff40", "|cffff8040"

local ventana
local material
local abiertos = {} -- [día] = true si se ven sus compras y ventas

local function Nombre(objeto)
    local nombre = C_Item.GetItemNameByID(objeto)
    if not nombre then C_Item.RequestLoadItemDataByID(objeto) end
    return nombre or "..."
end

local function Entero(n)
    return tostring(math.floor(n + 0.5))
end

local function ConSigno(cobre)
    if cobre >= 0 then return VERDE .. "+" .. JA.Dinero(cobre) .. "|r" end
    return NARANJA .. "-" .. JA.Dinero(-cobre) .. "|r"
end

function H.NombreDia(t)
    local dia = H.Dia(t)
    if dia == H.Dia(time()) then return "Hoy" end
    if dia == H.Dia(time() - 86400) then return "Ayer" end
    return date("%d/%m/%y", t)
end

local function Lineas(dias)
    local lineas = {}
    for _, d in ipairs(dias) do
        local t = d.compras[1] and d.compras[1].t or d.ventas[1].t
        local compro, vendio = d.compradas > 0, d.vendidas > 0
        lineas[#lineas + 1] = { dia = d.clave, celdas = {
            (abiertos[d.clave] and "- " or "+ ") .. H.NombreDia(t),
            compro and Entero(d.compradas) or "",
            compro and JA.Dinero(d.gastado / d.compradas) or "",
            vendio and Entero(d.vendidas) or "",
            vendio and JA.Dinero(d.ingreso / d.vendidas) or "",
            vendio and ConSigno(d.ingreso - d.coste) or "",
        } }
        if abiertos[d.clave] then
            for _, c in ipairs(d.compras) do
                lineas[#lineas + 1] = { texto = ("%s  Compraste %s a %s (%s)"):format(date("%H:%M", c.t),
                    Entero(c.n), JA.Dinero(c.coste / c.n), JA.Dinero(c.coste)) }
            end
            for _, v in ipairs(d.ventas) do
                local libres = v.n * (1 - v.pagado / v.material)
                lineas[#lineas + 1] = { texto = ("%s  Vendiste %s %s %s a %s (%s)%s"):format(date("%H:%M", v.t),
                    Entero(v.n), Nombre(v.objeto), v.donde == "vendedor" and "al vendedor" or "en subasta",
                    JA.Dinero(v.ingreso / v.n), JA.Dinero(v.ingreso),
                    libres >= 1 and (", " .. Entero(libres) .. " sin coste") or "") }
            end
        end
    end
    return lineas
end

local Pintar

local function CrearFila(i)
    local fila = CreateFrame("Button", nil, ventana.lista)
    fila:SetSize(ANCHO - 50, ALTO_FILA)
    fila:SetPoint("TOPLEFT", 0, -(i - 1) * ALTO_FILA)
    fila:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    fila.celdas = {}
    local x = 0
    for j, columna in ipairs(COLUMNAS) do
        fila.celdas[j] = fila:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        fila.celdas[j]:SetPoint("LEFT", x, 0)
        fila.celdas[j]:SetWidth(columna[2])
        fila.celdas[j]:SetJustifyH("LEFT")
        x = x + columna[2]
    end
    fila.texto = fila:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    fila.texto:SetPoint("LEFT", 16, 0)
    fila:SetScript("OnClick", function()
        if not fila.dia then return end
        abiertos[fila.dia] = not abiertos[fila.dia] or nil
        Pintar()
    end)
    return fila
end

function Pintar()
    if not ventana or not ventana:IsShown() then return end
    local materiales = H.ConDatos()
    material = material or materiales[1]
    local lineas = {}
    if not material then
        ventana.titulo:SetText("Historial de materiales")
        ventana.resumen:SetText("Aún no hay nada apuntado. Se rellena solo cuando compres materiales en la subasta "
            .. "y vendas lo que hagas con ellos.")
    else
        local dias, r = H.Resumen(material)
        lineas = Lineas(dias)
        local conversion = JA.Conversion(material)
        ventana.titulo:SetText(Nombre(material) .. (conversion and " > " .. Nombre(conversion.resultado) or ""))
        local partes = { "Ganado en total: " .. ConSigno(r.ganado) }
        if r.queda >= 1 then
            partes[#partes + 1] = ("Te quedan %s sin vender, que te costaron a %s"):format(Entero(r.queda),
                JA.Dinero(r.quedaCoste / r.queda))
        end
        if r.libreN >= 1 then
            partes[#partes + 1] = ("Aparte, de lo que picaste o ya tenías: vendiste %s por %s"):format(Entero(r.libreN),
                JA.Dinero(r.libreIngreso))
        end
        ventana.resumen:SetText(table.concat(partes, "\n"))
    end
    for _, boton in ipairs({ ventana.antes, ventana.despues }) do boton:SetShown(#materiales > 1) end
    for i, linea in ipairs(lineas) do
        local fila = ventana.filas[i] or CrearFila(i)
        ventana.filas[i] = fila
        fila.dia = linea.dia
        for j = 1, #COLUMNAS do fila.celdas[j]:SetText(linea.celdas and linea.celdas[j] or "") end
        fila.texto:SetText(linea.texto or "")
        fila:Show()
    end
    for i = #lineas + 1, #ventana.filas do ventana.filas[i]:Hide() end
    ventana.lista:SetHeight(math.max(#lineas * ALTO_FILA, 1))
end

local function Pasar(paso)
    local materiales = H.ConDatos()
    if #materiales == 0 then return end
    local actual = 1
    for i, m in ipairs(materiales) do
        if m == material then actual = i end
    end
    material = materiales[(actual - 1 + paso) % #materiales + 1]
    wipe(abiertos)
    Pintar()
end

local function BotonPasar(signo, paso)
    local boton = CreateFrame("Button", nil, ventana, "UIPanelButtonTemplate")
    boton:SetSize(24, 22)
    boton:SetText(signo)
    boton:SetScript("OnClick", function() Pasar(paso) end)
    return boton
end

local function CrearVentana()
    ventana = CreateFrame("Frame", "JuanHistorialMateriales", UIParent, "BackdropTemplate")
    ventana:Hide()
    ventana:SetSize(ANCHO, 420)
    ventana:SetPoint("CENTER")
    ventana:SetFrameStrata("DIALOG")
    ventana:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 14,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    ventana:SetBackdropColor(0.05, 0.05, 0.08, 0.97)
    ventana:SetClampedToScreen(true)
    ventana:EnableMouse(true)
    ventana:SetMovable(true)
    ventana:RegisterForDrag("LeftButton")
    ventana:SetScript("OnDragStart", ventana.StartMoving)
    ventana:SetScript("OnDragStop", ventana.StopMovingOrSizing)
    table.insert(UISpecialFrames, "JuanHistorialMateriales") -- se cierra con Escape

    local cerrar = CreateFrame("Button", nil, ventana, "UIPanelCloseButton")
    cerrar:SetPoint("TOPRIGHT", 0, 0)
    ventana.antes, ventana.despues = BotonPasar("<", -1), BotonPasar(">", 1)
    ventana.antes:SetPoint("TOPLEFT", 14, -12)
    ventana.despues:SetPoint("LEFT", ventana.antes, "RIGHT", 2, 0)
    ventana.titulo = ventana:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    ventana.titulo:SetPoint("LEFT", ventana.despues, "RIGHT", 10, 0)
    ventana.resumen = ventana:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    ventana.resumen:SetPoint("TOPLEFT", 16, -44)
    ventana.resumen:SetWidth(ANCHO - 32)
    ventana.resumen:SetJustifyH("LEFT")
    ventana.resumen:SetSpacing(3)

    local x = 16
    for _, columna in ipairs(COLUMNAS) do
        local cabecera = ventana:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
        cabecera:SetPoint("TOPLEFT", x, -104)
        cabecera:SetText(columna[1])
        x = x + columna[2]
    end
    local scroll = CreateFrame("ScrollFrame", nil, ventana, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 16, -122)
    scroll:SetPoint("BOTTOMRIGHT", -34, 14)
    ventana.lista = CreateFrame("Frame", nil, scroll)
    ventana.lista:SetSize(ANCHO - 50, 1)
    scroll:SetScrollChild(ventana.lista)
    ventana.filas = {}
end

-- Con un material se abre en él; sin nada, abre o cierra.
function H.Abrir(cual)
    if not ventana then CrearVentana() end
    if ventana:IsShown() and (not cual or cual == material) then
        ventana:Hide()
        return
    end
    if cual and cual ~= material then
        material = cual
        wipe(abiertos)
    end
    ventana:Show()
    Pintar()
end

H.AlCambiar(function() Pintar() end)

SLASH_HISTORIALMATERIALES1 = "/historial"
SlashCmdList["HISTORIALMATERIALES"] = function() H.Abrir() end
