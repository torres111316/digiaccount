-- =============================================================
-- AJUSTES DE PERÍODOS ANTERIORES EN LA FORMA 30 (IVA)
--
-- Habilita las casillas de la Declaración de IVA (Forma 30):
--   · Casilla 48 (ítem 7 · Ventas):  Ajustes a los Débitos Fiscales de períodos anteriores
--   · Casilla 38 (ítem 24 · Compras): Ajustes a los Créditos Fiscales de períodos anteriores
--
-- Ambas aceptan valores POSITIVOS o NEGATIVOS (igual que el portal del SENIAT).
-- Se guardan aparte de `libro_fiscal` para no alterar los totales de facturas
-- del período (casillas 46/47 y 35/36) y para que `calcularArrastres()` los
-- incorpore automáticamente al excedente de crédito fiscal de períodos siguientes.
--
-- `quincena`: 0 = período mensual completo, 1 = 1ra quincena, 2 = 2da quincena.
-- Usar 0 en lugar de NULL permite hacer upsert limpio por (empresa_id, periodo, quincena).
--
-- Ejecutar en: Supabase SQL Editor (una sola vez). Idempotente.
-- =============================================================

create table if not exists public.forma30_ajustes (
  id              uuid primary key default gen_random_uuid(),
  cuenta_id       uuid not null,
  empresa_id      uuid not null,
  periodo         text not null,                       -- 'aaaa-mm'
  quincena        smallint not null default 0,         -- 0 = mensual, 1 = 1ra Q, 2 = 2da Q
  ajuste_debito   numeric(18,2) not null default 0,    -- Casilla 48 (+ o -)
  ajuste_credito  numeric(18,2) not null default 0,    -- Casilla 38 (+ o -)
  motivo_debito   text,
  motivo_credito  text,
  actualizado_por text,
  actualizado_en  timestamptz not null default now(),
  constraint forma30_ajustes_periodo_valido  check (periodo ~ '^\d{4}-\d{2}$'),
  constraint forma30_ajustes_quincena_valida check (quincena in (0, 1, 2)),
  unique (empresa_id, periodo, quincena)
);

comment on table public.forma30_ajustes is
  'Ajustes a los Débitos (casilla 48) y Créditos (casilla 38) Fiscales de períodos anteriores en la Forma 30.';

create index if not exists forma30_ajustes_empresa_periodo
  on public.forma30_ajustes (empresa_id, periodo, quincena);

alter table public.forma30_ajustes enable row level security;

drop policy if exists tenant_forma30_ajustes on public.forma30_ajustes;
create policy tenant_forma30_ajustes on public.forma30_ajustes for all
  using (empresa_id in (select id from public.empresas where cuenta_id = public.mi_cuenta_id())
         or public.soy_superadmin())
  with check (empresa_id in (select id from public.empresas where cuenta_id = public.mi_cuenta_id())
              or public.soy_superadmin());
