# Los addons de Juan: ideas

Un solo repo (`juan-wow-addons`) con varios addons para WoW Forever. Cada uno es una carpeta y se activa o desactiva por separado en Accesorios. Se publica al cambiar `VERSION` y WowUp lo instala.

## Hecho

**Mejor Valor Bolsa (3.1.0).** Cuánto vale lo que llevas, cuánto ganas en cada aventura y lo que tienes en la subasta.

Por comprobar en el juego: que los montones en subasta se lean con el precio entero y no por unidad.

**Menos Valor** (idea 1), **Mover Todo** (idea 4) y **Correo Con Hueco** (idea 5). Por probar en el juego.

**Pieza común:** el cálculo del valor está en `JuansAddons`, para que todos den la misma cifra.

## 2. Qué vender en subasta y qué al vendedor

Un icono en la pestaña de ventas de la subasta que diga qué compensa subastar.

- Por decidir: ¿pestaña normal o la de Auctionator?
- Por ver: qué marca ahora Profiteer.
- Posible extra: un botón que venda de golpe todo lo que va al vendedor.

## 3. Valorar los materiales por lo que se fabrica con ellos

Mejora de Mejor Valor Bolsa. El paño mágico cuenta como venda y el mineral como lingote, porque nunca se venden en bruto.

**Versión 1**
- Pantalla de configuración con conversiones: objeto → resultado.
- Una sola conversión por objeto (mineral de hierro → lingote de hierro).

**Más adelante**
- Elegir sola la receta que más valga (estaño → lingote de estaño o bronce).
- Leer las recetas del juego en vez de apuntarlas a mano.

**A tener en cuenta**
- Guardar también las cantidades: hay recetas que gastan 2 y sacan 1.
- Si el material en bruto vale más que el resultado, avisar en vez de callarlo.
- Ejemplo real (24 dic): fundir cobre o estaño comprados perdía dinero, y el bronce ganaba 1p 23c.
- Las recetas con varios materiales (bronce) pueden contar lo mismo dos veces.
- Restar lo que haya que comprar al vendedor para fabricarlo.
- Al comprar paño, la cifra sube al momento, aunque la ganancia aún no esté cobrada.
- Paño comprado antes de empezar la aventura: ya cuenta como venda desde el inicio, así que hacer y vender las vendas durante la aventura no suma nada.
