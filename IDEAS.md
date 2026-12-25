# Los addons de Juan: ideas

Un solo repo (`juan-wow-addons`) con varios addons para WoW Forever. Cada uno es una carpeta y se activa o desactiva por separado en Accesorios. Se publica al cambiar `VERSION` y WowUp lo instala.

## Hecho

**Mejor Valor Bolsa (3.1.0).** Cuánto vale lo que llevas, cuánto ganas en cada aventura y lo que tienes en la subasta.

Por comprobar en el juego: que lo vendido por cobrar se lea con el importe entero.

**Menos Valor** (idea 1) y **Correo Con Hueco** (idea 5), probados en el juego. **Mover Todo** (idea 4), por probar.

**Conversiones (idea 3):** el paño mágico cuenta como venda y los minerales como lingotes. Por probar en el juego.

**Calculadora de Compra (idea A):** cuánto paño compensa comprar y cuánto ganas. Por probar en el juego.

**Dónde Vender (idea 2):** marcas en la pestaña Venta de Auctionator. Por probar en el juego.

**Historial de Materiales (idea 6):** compras, ventas y ganancia de cada material con `/historial`. Lo picado y lo que ya tenía van aparte y sin coste. Por probar en el juego.

**Pieza común:** el cálculo del valor está en `JuansAddons`, para que todos den la misma cifra.

## 2. Elegir recetas en `/juan`

Cada material sale con las recetas que el personaje se sabe y una casilla en cada una. Las nuevas aparecen desactivadas. Con varias activadas cuenta la que más da; sin ninguna, el material cuenta en bruto.

## 3. Recetas de varios materiales

Bronce, acero y demás. Lo que llevas en la bolsa se reparte sin contar nada dos veces, y lo que sobra cuenta suelto.

## 7. `/juan` como ventana principal

Que `/juan` abra una ventana propia con pestañas, y no solo la pantalla de materiales:

- **Recetas:** el selector de la idea 2.
- **Historial:** lo que hoy abre `/historial`.
- **Calculadora:** la tabla de ganancia. Los precios de cada lote solo se pueden leer con la subasta abierta.
- **Ajustes:** una casilla para encender o apagar cada función.

Encaja con la limpieza: con las casillas se pueden juntar los addons sin perder el poder apagarlos por separado.

## Limpieza

Después de usarlos unos días: ver qué addons usa de verdad, y quitar o juntar el resto.

## Descartadas

Vender de golpe lo del vendedor, historial de aventuras, aviso de Revancha, objetivo de oro, aviso de bolsa casi llena y aviso de ventas.
