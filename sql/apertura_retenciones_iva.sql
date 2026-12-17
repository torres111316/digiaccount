-- =============================================================
-- APERTURA · Renglón para Retenciones de IVA por descontar (1.1.3.05)
--
-- Agrega en `apertura_guia` el renglón dedicado a las retenciones de IVA
-- sufridas acumuladas al corte (ítem 39 / casilla 67 de la última Forma 30),
-- para que al cerrar la apertura entren en la cuenta 1.1.3.05 y se arrastren
-- automáticamente a la casilla 54 (ítem 33) de la Forma 30 siguiente.
--
-- Ejecutar en: Supabase SQL Editor (una sola vez). Idempotente.
-- =============================================================

insert into public.apertura_guia (id, grupo, titulo, ayuda, lado, detallado, orden, cuenta) values
  ('ret_iva_desc', 'fiscal', 'Retenciones de IVA por descontar',
   'Saldo de retenciones de IVA sufridas (casilla 67 de la última declaración) aún sin descontar. Entra en la casilla 54 de la Forma 30.',
   'debe', false, 81, '1.1.3.05')
on conflict (id) do update set
  grupo     = excluded.grupo,
  titulo    = excluded.titulo,
  ayuda     = excluded.ayuda,
  lado      = excluded.lado,
  detallado = excluded.detallado,
  orden     = excluded.orden,
  cuenta    = excluded.cuenta;
