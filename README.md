# Los addons de Juan

Addons para World of Warcraft: Forever. Van todos en el mismo paquete y cada uno se activa o desactiva en **Accesorios**.

| Addon | Qué hace |
|---|---|
| **Mejor Valor Bolsa** | Cuánto vale lo que llevas, cuánto ganas en cada aventura y lo que tienes en la subasta. Usa los precios de Auctionator. |

Las ideas pendientes están en [IDEAS.md](IDEAS.md).

## Instalar con WowUp

1. Instala [WowUp](https://wowup.io), la versión normal. La que se llama WowUp-CF incluye CurseForge y no hace falta.
2. Elige **World of Warcraft: Forever** como cliente.
3. En la pestaña de buscar addons, pulsa **Instalar desde URL** y pega `https://github.com/juanca37/wow-addons`.
4. Si WowUp reconoce addons que ya llevas con CurseForge, márcalos como ignorados para que no los actualicen los dos programas.

Antes de instalarlo por primera vez, borra la carpeta `MejorValorBolsa` que hubieras copiado a mano. Tus datos no se pierden: el juego los guarda en otro sitio.

## Instalar a mano

Descarga el zip de la [última versión](https://github.com/juanca37/wow-addons/releases/latest) y copia las carpetas de dentro en `_forever_\Interface\AddOns`.

## Publicar una versión

En GitHub: **Actions > Publicar versión > Run workflow**, escribe la versión (`v3.2.0`) y confirma. Funciona también desde el navegador del móvil.

O desde la terminal:

```
git tag v3.2.0
git push origin v3.2.0
```

GitHub empaqueta los addons y publica la versión. WowUp la encuentra en la siguiente comprobación.

## Añadir un addon

Crea una carpeta con un `.toc` que se llame igual, y pon `## Version: @version@` dentro. Al publicar se incluye solo.
