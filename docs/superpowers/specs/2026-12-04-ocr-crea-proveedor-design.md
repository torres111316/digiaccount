# El agente OCR registra al proveedor que no existe

**Fecha:** 2026-12-04 · **Tamaño:** cambio pequeño · **Aprobado por Luis en la conversación**

## Por qué

Al registrar una compra con el Agente OCR, la factura se lee bien (nombre, RIF,
montos), pero si el proveedor no está en Terceros hay que salir a crearlo a mano
aunque la factura trae sus datos. Luis quiere que el agente lo registre solo.

## Qué hace

Al terminar de leer la factura (Libro de Compras → «Registrar compra», campo
«Factura del proveedor»):

1. Se busca el RIF leído en los terceros de la cuenta (comparando el RIF
   normalizado, sin guiones ni espacios).
2. **No existe** → se crea como proveedor con nombre y RIF de la factura
   (tipo de persona deducido de la letra del RIF) y se avisa:
   «Proveedor X registrado en Terceros».
3. **Existe, pero solo como cliente** → se le marca también proveedor.
4. **RIF leído con formato inválido** (no es letra V/E/J/G/P/C + 8 o 9 dígitos)
   → no se crea nada; se pide revisar el RIF.
5. El recién creado entra a la lista del formulario y a la de Terceros, para que
   el buscador lo reconozca sin recargar.

## No hace (por ahora)

- No guarda el domicilio: el lector de n8n no lo devuelve todavía. Ajustar el
  flujo de n8n es un paso aparte.
- No toca ventas ni el OCR de comprobantes de Tesorería.

## Approaches

- **Crear al leer (elegido):** el proveedor queda listo antes de guardar; es lo
  que pidió Luis y lo mismo que ya hace el importador de libros
  (`assets/importador.js`, «El tercero, si no existe; o el rol que le falte»).
- Crear al guardar la compra: descartado; si el usuario corrige el RIF a mano
  después de leer, igual habría que validar, y el aviso llegaría tarde.
- Preguntar antes de crear: descartado; Luis pidió que el agente lo haga.

## Lo que queda al que lo construye

- El índice único `terceros_rif_unico_por_cuenta` impide duplicados; si el
  insert choca con él (otra pestaña lo creó), se recarga la lista y se sigue.
- Sin sesión o sin `cuenta_id`, no se crea y se avisa.
