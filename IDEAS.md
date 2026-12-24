# Los addons de Juan: ideas

Un solo repo privado (`wow-addons`) con varios addons para WoW Forever. Cada uno es una carpeta y se activa o desactiva por separado en Accesorios. Se publica con un tag y WowUp lo instala.

**Orden:** primero el repo y WowUp, luego refinar las ideas y después programar.

## Hecho

**Mejor Valor Bolsa (3.1.0).** Cuánto vale lo que llevas, cuánto ganas en cada aventura y lo que tienes en la subasta.

Por comprobar en el juego: que los montones en subasta se lean con el precio entero y no por unidad.

## 1. Marcar lo que menos vale

Un botón que marca en la bolsa el montón más barato, para cuando se llena. Addon aparte.

- Ya está programado, pero dentro de Mejor Valor Bolsa 3.2.0. Falta separarlo.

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

## 4. Vender de golpe todos los montones de un objeto

Para vender las vendas al vendedor con un solo clic.

- De momento: **Move 'em All** (CurseForge), con Shift + clic derecho.
- Hacerlo en nuestros addons solo si es sencillo. Si se complica, nos quedamos con ese.

## 5. Recoger el correo sin llenar la bolsa

Dejar siempre 1 hueco libre al sacar las compras de la subasta, para poder craftear.

- Ya existe para Forever: **Parcel** (código en GitHub) y **Ultimate Postal** dejan elegir los huecos libres. No hace falta programarlo.

## Decisión pendiente

Las ideas 1, 2 y 3 usan el mismo cálculo de valor. Conviene sacarlo a una pieza común para que los tres addons den siempre la misma cifra.
