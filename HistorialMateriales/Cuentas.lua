-- Historial de Materiales: las cuentas.
-- Cada compra es un lote. Al vender lo fabricado se gastan los lotes por orden,
-- del más antiguo al más nuevo, y así se sabe lo que costó. Lo picado y lo que ya
-- tenías son lotes sin coste.
--
-- HistorialMaterialesDB = {
--   lotes  = { [material] = { { t, tipo, n, queda, coste }, ... } },
--            tipo: "compra", "libre" (sin coste) o "devuelto" (recomprado al vendedor)
--   ventas = { [material] = { { t, objeto, donde, n, ingreso, material, pagado, coste }, ... } },
--            material: unidades de material gastadas; pagado: cuántas de ellas compraste
--   previo = { [material] = true }, previoSubasta = true si ya se apuntó lo que tenías
-- }

local _, H = ...
local JA = JuansAddons
JA.Historial = H

local avisar

function H.DB()
    HistorialMaterialesDB = HistorialMaterialesDB or {}
    local db = HistorialMaterialesDB
    db.lotes, db.ventas, db.previo = db.lotes or {}, db.ventas or {}, db.previo or {}
    return db
end

function H.AlCambiar(funcion)
    avisar = funcion
end

local function Avisar()
    if avisar then avisar() end
end

local function Lista(tabla, material)
    tabla[material] = tabla[material] or {}
    return tabla[material]
end

function H.Dia(t)
    return date("%Y-%m-%d", t)
end

-- El material del que sale un objeto y cuánto se gasta en cada uno. Un material
-- vendido en bruto se gasta a sí mismo. nil si no es de los que se siguen.
function H.Origen(objeto)
    local directo, posible, razon
    for _, material in ipairs(JA.Materiales()) do
        local receta = JA.OpcionesDe(material)[objeto]
        if receta and (not posible or JA.Elegida(material) == objeto) then
            posible, razon = material, receta.gasta / receta.saca
        end
        directo = directo or material == objeto
    end
    if posible then return posible, razon end
    if directo then return objeto, 1 end
end

function H.EsMaterial(objeto)
    for _, material in ipairs(JA.Materiales()) do
        if material == objeto then return true end
    end
    return false
end

-- ----------------------------------------------------------------------------
-- APUNTAR
-- ----------------------------------------------------------------------------

function H.Comprar(material, n, coste)
    table.insert(Lista(H.DB().lotes, material), { t = time(), tipo = "compra", n = n, queda = n, coste = coste })
    Avisar()
end

-- Material que no te ha costado nada. `antes` lo pone como lo más antiguo.
function H.Libre(material, n, antes)
    if n <= 0 then return end
    local lotes = Lista(H.DB().lotes, material)
    local ultimo = lotes[#lotes]
    if antes then
        table.insert(lotes, 1, { t = time(), tipo = "libre", n = n, queda = n, coste = 0 })
    elseif ultimo and ultimo.tipo == "libre" and H.Dia(ultimo.t) == H.Dia(time()) then
        ultimo.n, ultimo.queda = ultimo.n + n, ultimo.queda + n
    else
        lotes[#lotes + 1] = { t = time(), tipo = "libre", n = n, queda = n, coste = 0 }
    end
    Avisar()
end

-- Gasta material de los lotes. Devuelve cuánto era comprado y lo que costó.
local function Gastar(material, cantidad)
    local pagado, coste = 0, 0
    for _, lote in ipairs(Lista(H.DB().lotes, material)) do
        if cantidad <= 0 then break end
        local n = math.min(lote.queda, cantidad)
        if n > 0 then
            lote.queda, cantidad = lote.queda - n, cantidad - n
            if lote.tipo ~= "libre" then
                pagado, coste = pagado + n, coste + lote.coste * n / lote.n
            end
        end
    end
    return pagado, coste
end

-- `ingreso` es lo que recibes, sin la comisión. `donde`: "vendedor" o "subasta".
function H.Vender(objeto, n, ingreso, donde)
    local material, razon = H.Origen(objeto)
    if not material or n <= 0 then return end
    local gastado = n * razon
    local pagado, coste = Gastar(material, gastado)
    local ventas = Lista(H.DB().ventas, material)
    local v = ventas[#ventas]
    -- Las ventas iguales y seguidas del mismo día van juntas.
    if not (v and v.objeto == objeto and v.donde == donde and H.Dia(v.t) == H.Dia(time())) then
        v = { objeto = objeto, donde = donde, n = 0, ingreso = 0, material = 0, pagado = 0, coste = 0 }
        ventas[#ventas + 1] = v
    end
    v.t = time()
    v.n, v.ingreso, v.material = v.n + n, v.ingreso + ingreso, v.material + gastado
    v.pagado, v.coste = v.pagado + pagado, v.coste + coste
    Avisar()
end

-- Recomprar al vendedor deshace la venta y devuelve el material con su coste.
function H.Recomprar(objeto, n)
    local material = H.Origen(objeto)
    if not material then return end
    local ventas = Lista(H.DB().ventas, material)
    for i = #ventas, 1, -1 do
        local v = ventas[i]
        if v.objeto == objeto and v.donde == "vendedor" then
            local parte = math.min(n / v.n, 1)
            local pagado, libre = v.pagado * parte, (v.material - v.pagado) * parte
            local lotes = Lista(H.DB().lotes, material)
            if libre > 0 then
                table.insert(lotes, 1, { t = v.t, tipo = "libre", n = libre, queda = libre, coste = 0 })
            end
            if pagado > 0 then
                table.insert(lotes, 1, { t = v.t, tipo = "devuelto", n = pagado, queda = pagado, coste = v.coste * parte })
            end
            for _, campo in ipairs({ "n", "ingreso", "material", "pagado", "coste" }) do
                v[campo] = v[campo] * (1 - parte)
            end
            if parte == 1 then table.remove(ventas, i) end
            Avisar()
            return
        end
    end
end

-- ----------------------------------------------------------------------------
-- CONSULTAR
-- ----------------------------------------------------------------------------

-- Precio por unidad, cantidad y momento de la última compra, o nil.
function H.UltimaCompra(material)
    local lotes = H.DB().lotes[material] or {}
    for i = #lotes, 1, -1 do
        if lotes[i].tipo == "compra" then
            return lotes[i].coste / lotes[i].n, lotes[i].n, lotes[i].t
        end
    end
end

-- Materiales con alguna compra o venta, los usados hace menos primero.
function H.ConDatos()
    local ultima = {}
    for material, lotes in pairs(H.DB().lotes) do
        for _, lote in ipairs(lotes) do
            if lote.tipo == "compra" then ultima[material] = math.max(ultima[material] or 0, lote.t) end
        end
    end
    for material, ventas in pairs(H.DB().ventas) do
        for _, v in ipairs(ventas) do ultima[material] = math.max(ultima[material] or 0, v.t) end
    end
    local lista = {}
    for material in pairs(ultima) do lista[#lista + 1] = material end
    table.sort(lista, function(a, b)
        if ultima[a] ~= ultima[b] then return ultima[a] > ultima[b] end
        return a < b
    end)
    return lista
end

-- Los días de un material, del más nuevo al más viejo, y el resumen. Lo ganado
-- cuenta solo lo hecho con material comprado; lo demás va en `libre`.
function H.Resumen(material)
    local dias, porDia = {}, {}
    local resumen = { ganado = 0, queda = 0, quedaCoste = 0, libreN = 0, libreIngreso = 0 }
    local function Del(t)
        local clave = H.Dia(t)
        if not porDia[clave] then
            porDia[clave] = { clave = clave, compras = {}, ventas = {}, compradas = 0, gastado = 0,
                vendidas = 0, ingreso = 0, coste = 0 }
            dias[#dias + 1] = porDia[clave]
        end
        return porDia[clave]
    end
    for _, lote in ipairs(H.DB().lotes[material] or {}) do
        if lote.tipo == "compra" then
            local dia = Del(lote.t)
            dia.compras[#dia.compras + 1] = lote
            dia.compradas, dia.gastado = dia.compradas + lote.n, dia.gastado + lote.coste
        end
        if lote.tipo ~= "libre" then
            resumen.queda = resumen.queda + lote.queda
            resumen.quedaCoste = resumen.quedaCoste + lote.coste * lote.queda / lote.n
        end
    end
    for _, v in ipairs(H.DB().ventas[material] or {}) do
        local dia = Del(v.t)
        dia.ventas[#dia.ventas + 1] = v
        local parte = v.pagado / v.material
        dia.vendidas, dia.ingreso = dia.vendidas + v.n * parte, dia.ingreso + v.ingreso * parte
        dia.coste = dia.coste + v.coste
        resumen.ganado = resumen.ganado + v.ingreso * parte - v.coste
        resumen.libreN = resumen.libreN + v.n * (1 - parte)
        resumen.libreIngreso = resumen.libreIngreso + v.ingreso * (1 - parte)
    end
    table.sort(dias, function(a, b) return a.clave > b.clave end)
    return dias, resumen
end
