# El agente OCR registra al proveedor — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Al leer una factura de compra con OCR, si el proveedor no está en Terceros, crearlo (o marcarle el rol de proveedor).

**Architecture:** Una función pura en `assets/terceros.js` decide qué hacer (`decidirProveedorOcr`); otra con efectos (`window.__registrarProveedorOcr`) la aplica contra Supabase y la lista en memoria. El formulario de compras (`assets/app.js`, handler del OCR) la llama después de llenar nombre y RIF.

**Tech Stack:** JS del navegador sin build, Supabase JS, pruebas en `herramientas/pruebas/correr.js` (eval de tramos del código real).

**Spec:** `docs/superpowers/specs/2026-12-04-ocr-crea-proveedor-design.md`

## Global Constraints

- RIF válido: `^[VEJGPC]\d{8,9}$` tras normalizar (mayúsculas, sin nada que no sea letra o dígito).
- Tipo de persona por la letra: el mapa existente `TIPO_POR_LETRA` de `terceros.js`.
- Nombre en MAYÚSCULAS y sin espacios sobrantes (como la ficha de Terceros).
- Nuevo tercero: `es_proveedor: true`, `es_cliente: false`, `condicion_fiscal: 'Contribuyente ordinario'`, `agente_retencion: false`.

## Review Focus

- RIF leído con guiones/espacios («J-12345678-9») → debe encontrar al existente «J123456789».
- RIF que existe solo como cliente → marcar proveedor, no duplicar.
- Choque con el índice único (otra pestaña lo creó) → recargar y seguir sin error rojo.
- OCR sin nombre de proveedor → no crear.
- Sin sesión / sin `cuenta_id` → no crear.

---

### Task 1: Decidir qué hacer con el proveedor leído

**Files:**
- Modify: `assets/terceros.js` (tras `TIPO_POR_LETRA`)
- Test: `herramientas/pruebas/correr.js` (bloque nuevo al final)

**Interfaces:**
- Produces: `decidirProveedorOcr(lista, leido) -> { accion, tercero?, fila? }`
  - `lista`: `[{ id, nombre, rif, cli, prov }]` (lo que da `__getTerceros`)
  - `leido`: `{ proveedor, rif }`
  - `accion`: `'rif_invalido' | 'sin_nombre' | 'ya_existe' | 'marcar_proveedor' | 'crear'`

- [ ] Prueba: RIF inválido, sin nombre, ya existe (con guiones), solo cliente → marcar, nuevo → crear con fila exacta.
- [ ] Correr `node herramientas/pruebas/correr.js` → falla (no encuentra el tramo).
- [ ] Implementar.
- [ ] Correr → TODO OK.

### Task 2: Aplicarlo y llamarlo desde la compra

**Files:**
- Modify: `assets/terceros.js` (`window.__registrarProveedorOcr(leido) -> Promise<{ accion, tercero?, error? }>`)
- Modify: `assets/app.js` (handler `factEl` change del OCR)
- Modify: `sw.js` (versión del caché)

- [ ] Prueba de texto: el handler del OCR llama a `__registrarProveedorOcr` y empuja el creado a la lista del formulario.
- [ ] Implementar: insert con `.select().single()`; si `code === '23505'`, `cargarTerceros()` y devolver `ya_existe`; update `es_proveedor` para marcar; actualizar `DB` y `render()`.
- [ ] Correr pruebas → TODO OK; `node --check` de los archivos.
- [ ] Commit.
