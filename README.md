# Los addons de Juan

Addons para World of Warcraft: Forever. Van todos en el mismo paquete y cada uno se activa o desactiva en **Accesorios**.

| Addon | Qué hace |
|---|---|
| **Juan's Addons** | La pieza común: tiene que estar activada para que funcionen los demás. `/juan` abre la ventana con las recetas, el historial, la calculadora y los ajustes para apagar lo que no uses. |
| **Mejor Valor Bolsa** | Cuánto vale lo que llevas, cuánto ganas en cada aventura y lo que tienes en la subasta. |
| **Menos Valor** | Un botón en la bolsa que marca el montón que menos vale. |
| **Mover Todo** | Mayús + clic derecho mueve todos los montones de un objeto: al vendedor, al banco o al correo. |
| **Correo Con Hueco** | "Abrir todo" deja siempre un hueco libre en la bolsa. |
| **Calculadora de Compra** | Al mirar un material en la subasta dice cuánto ganas fabricando con él, según hasta qué precio compres. |
| **Dónde Vender** | En la pestaña Venta de Auctionator marca lo que más renta con cada objeto: vendedor, subasta o fabricar. El tooltip dice los precios. |
| **Historial de Materiales** | A qué precio compraste cada material, a cuánto vendiste lo que hiciste con él y cuánto ganaste. Se abre con `/historial`. |

Los precios de subasta salen de Auctionator.

Las ideas pendientes están en [IDEAS.md](IDEAS.md).

## Instalar con WowUp

1. Instala [WowUp](https://wowup.io), la versión normal. La que se llama WowUp-CF incluye CurseForge y no hace falta.
2. Elige **World of Warcraft: Forever** como cliente.
3. En la pestaña de buscar addons, pulsa **Instalar desde URL** y pega `https://github.com/juanca37/juan-wow-addons`.
4. Si WowUp reconoce addons que ya llevas con CurseForge, márcalos como ignorados para que no los actualicen los dos programas.

Antes de instalarlo por primera vez, borra la carpeta `MejorValorBolsa` que hubieras copiado a mano. Tus datos no se pierden: el juego los guarda en otro sitio.

## Instalar a mano

Descarga el zip de la [última versión](https://github.com/juanca37/juan-wow-addons/releases/latest) y copia las carpetas de dentro en `_forever_\Interface\AddOns`.

## Publicar una versión

Cambia el número del archivo `VERSION` y súbelo a `main`. GitHub crea el tag, empaqueta los addons y publica la versión. WowUp la encuentra en la siguiente comprobación.

Los demás cambios en `main` no publican nada.

## Añadir un addon

Crea una carpeta con un `.toc` que se llame igual, y pon `## Version: @version@` dentro. Al publicar se incluye solo.

El código va en inglés: variables, funciones, comentarios y datos guardados. Los textos que se ven en el juego van en español.
