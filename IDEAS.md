# Los addons de Juan: ideas

Un solo repo (`juan-wow-addons`) con varios addons para WoW Forever. Cada uno es una carpeta y se activa o desactiva por separado en Accesorios. Se publica al cambiar `VERSION` y WowUp lo instala.

## Hecho

**Mejor Valor Bolsa (3.1.0).** Cuánto vale lo que llevas, cuánto ganas en cada aventura y lo que tienes en la subasta.

Por comprobar en el juego: que lo vendido por cobrar se lea con el importe entero.

**Menos Valor** (idea 1), **Mover Todo** (idea 4) y **Correo Con Hueco** (idea 5). Por probar en el juego.

**Conversiones (idea 3):** el paño mágico cuenta como venda y los minerales como lingotes. Por probar en el juego.

**Calculadora de Compra (idea A):** cuánto paño compensa comprar y cuánto ganas. Por probar en el juego.

**Dónde Vender (idea 2):** marcas en la pestaña Venta de Auctionator. Por probar en el juego.

**Pieza común:** el cálculo del valor está en `JuansAddons`, para que todos den la misma cifra.

## 2. Vender de golpe lo del vendedor

Dónde Vender ya marca qué renta más al vendedor. Posible extra: un botón que lo venda todo de una vez.

## 3. Mejoras de las conversiones

La primera versión ya está: cada material cuenta como lo que se fabrica con él, se elige con `/juan` y las recetas de un solo material se leen del juego.

- Elegir sola la receta que más valga.
- Recetas con varios materiales (bronce, acero), sin contar lo mismo dos veces y restando lo que se compra al vendedor.

## 6. Historial de compras y ventas

A qué precio compra cada material (hierro, paño, seda), a qué precio vende lo que fabrica con él, y cuánto gana. Verlo dentro del juego, por día y por tanda.

- Journalator ya apunta compras y ventas en Forever, pero no une el material con lo que se fabrica con él.
- Por decidir: qué coste tiene el mineral que pica él mismo.

## Propuestas sin decidir

- **Historial de aventuras:** cuánto ganaste en cada una y por hora, para saber qué sitio o qué negocio rinde más.
- **Objetivo de oro:** cuánto falta para la montura contando la bolsa y la subasta.
- **Aviso de bolsa casi llena.**
- **Aviso de ventas:** un mensaje con lo vendido en la subasta y lo que ganas con ello.
