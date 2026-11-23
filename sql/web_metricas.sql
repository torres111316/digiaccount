-- =============================================================
-- MÉTRICAS DEL SITIO WEB (digiaccount.io) · para la Consola del Fundador
--
-- Medición propia, sin cookies ni servicios de terceros:
--   · La web registra cada página vista y cada clic a WhatsApp llamando a
--     web_registrar() con la llave pública (anon). No guarda IP ni nombre:
--     solo la página, de dónde llegó (el dominio), el tipo de equipo y un
--     número de sesión al azar que vive mientras la pestaña está abierta.
--   · n8n revisa cada 30 min que las páginas principales respondan y lo
--     anota en web_estado (con service_role).
--   · El fundador lo ve todo junto con web_resumen(días).
-- Tablas GLOBALES de DigiAccount (no de ninguna cuenta cliente). No toca
-- ninguna otra tabla. Idempotente.
-- =============================================================

create table if not exists public.web_eventos (
  id          bigserial primary key,
  creado_en   timestamptz not null default now(),
  tipo        text not null check (tipo in ('visita','whatsapp')),
  pagina      text not null,                 -- ruta: /, /curso/, /software/…
  canal       text not null,                 -- Google, Facebook, Instagram, WhatsApp, TikTok, LinkedIn, YouTube, Directo, Interno, Otro
  referente   text,                          -- dominio de donde llegó (sin ruta)
  campana     text,                          -- ?o= o utm_source (flyer, pendon…)
  cta         text,                          -- clics: qué botón
  dispositivo text check (dispositivo in ('movil','escritorio')),
  sesion      text                           -- al azar, por pestaña (sessionStorage)
);
create index if not exists idx_web_eventos_fecha on public.web_eventos (creado_en desc);
create index if not exists idx_web_eventos_tipo on public.web_eventos (tipo, creado_en desc);

create table if not exists public.web_estado (
  id          bigserial primary key,
  revisado_en timestamptz not null default now(),
  url         text not null,
  codigo      int,                           -- 200, 404, 502… (null = no respondió)
  ms          int,                           -- tiempo de respuesta
  ok          boolean not null
);
create index if not exists idx_web_estado on public.web_estado (url, revisado_en desc);

alter table public.web_eventos enable row level security;
alter table public.web_estado enable row level security;
drop policy if exists web_eventos_admin on public.web_eventos;
create policy web_eventos_admin on public.web_eventos for select using (public.soy_superadmin());
drop policy if exists web_estado_admin on public.web_estado;
create policy web_estado_admin on public.web_estado for select using (public.soy_superadmin());

-- ── La web registra un evento (llave pública) ────────────────────────────
-- Todo se valida aquí: la web no puede escribir otra cosa ni en otro lado.
create or replace function public.web_registrar(p jsonb) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_tipo text := p->>'tipo';
  v_pagina text := left(coalesce(nullif(trim(p->>'pagina'), ''), '/'), 200);
  v_ref text := lower(left(coalesce(trim(p->>'referente'), ''), 120));
  v_sesion text := left(nullif(trim(p->>'sesion'), ''), 40);
  v_canal text;
begin
  if v_tipo not in ('visita','whatsapp') then return; end if;
  if v_pagina !~ '^/' then return; end if;
  v_ref := regexp_replace(v_ref, '^www\.', '');
  v_canal := case
    when v_ref = '' then 'Directo'
    when v_ref like '%digiaccount.io' then 'Interno'
    when v_ref ~ '(^|\.)google\.' or v_ref ~ '(^|\.)bing\.' or v_ref like '%duckduckgo%' or v_ref like '%yahoo.%' then 'Google'
    when v_ref ~ '(^|\.)(facebook|fb)\.' or v_ref like 'l.facebook%' or v_ref like 'm.facebook%' then 'Facebook'
    when v_ref like '%instagram.%' then 'Instagram'
    when v_ref like '%whatsapp.%' or v_ref = 'wa.me' then 'WhatsApp'
    when v_ref like '%tiktok.%' then 'TikTok'
    when v_ref like '%linkedin.%' or v_ref = 'lnkd.in' then 'LinkedIn'
    when v_ref like '%youtube.%' or v_ref = 'youtu.be' then 'YouTube'
    when v_ref like '%chatgpt%' or v_ref like '%openai%' or v_ref like '%perplexity%' or v_ref like '%claude.ai' or v_ref like '%gemini.google%' then 'IA (ChatGPT y otros)'
    else 'Otro' end;
  -- La misma sesión no cuenta dos veces la misma página en 30 segundos (recargas).
  if v_sesion is not null and exists (select 1 from public.web_eventos
      where sesion = v_sesion and tipo = v_tipo and pagina = v_pagina and creado_en > now() - interval '30 seconds') then
    return;
  end if;
  insert into public.web_eventos (tipo, pagina, canal, referente, campana, cta, dispositivo, sesion)
  values (v_tipo, v_pagina, v_canal, nullif(v_ref, ''), left(nullif(trim(p->>'campana'), ''), 40),
          left(nullif(trim(p->>'cta'), ''), 60),
          case when p->>'dispositivo' in ('movil','escritorio') then p->>'dispositivo' end, v_sesion);
end $$;
revoke all on function public.web_registrar(jsonb) from public;
grant execute on function public.web_registrar(jsonb) to anon, authenticated, service_role;

-- ── Resumen para la Consola del Fundador ─────────────────────────────────
-- Solo el fundador: cualquier otro recibe un error.
create or replace function public.web_resumen(p_dias int default 30) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  desde timestamptz := (date_trunc('day', now() at time zone 'America/Caracas') - make_interval(days => greatest(p_dias, 1) - 1)) at time zone 'America/Caracas';
  hoy timestamptz := date_trunc('day', now() at time zone 'America/Caracas') at time zone 'America/Caracas';
  r jsonb;
  v_n int;
begin
  if not public.soy_superadmin() then raise exception 'Solo el fundador'; end if;
  with ev as (select * from public.web_eventos where creado_en >= desde),
  vis as (select * from ev where tipo = 'visita')
  select jsonb_build_object(
    'dias', p_dias,
    'visitas', (select count(*) from vis),
    'sesiones', (select count(distinct coalesce(sesion, id::text)) from vis),
    'visitas_hoy', (select count(*) from vis where creado_en >= hoy),
    'sesiones_hoy', (select count(distinct coalesce(sesion, id::text)) from vis where creado_en >= hoy),
    'movil_pct', (select case when count(*) = 0 then null else round(100.0 * count(*) filter (where dispositivo = 'movil') / count(*)) end from vis),
    'whatsapp', (select count(*) from ev where tipo = 'whatsapp'),
    'por_dia', coalesce((select jsonb_agg(jsonb_build_object('dia', d, 'visitas', n, 'sesiones', s) order by d) from (
        select (creado_en at time zone 'America/Caracas')::date d, count(*) n, count(distinct coalesce(sesion, id::text)) s from vis group by 1) x), '[]'),
    'paginas', coalesce((select jsonb_agg(jsonb_build_object('pagina', pagina, 'visitas', n, 'whatsapp', w) order by n desc) from (
        select pagina, count(*) filter (where tipo = 'visita') n, count(*) filter (where tipo = 'whatsapp') w
          from ev group by pagina order by 2 desc limit 15) x), '[]'),
    'canales', coalesce((select jsonb_agg(jsonb_build_object('canal', canal, 'sesiones', n) order by n desc) from (
        -- el canal de cada sesión es el de su primera página (por dónde entró)
        select canal, count(*) n from (select distinct on (coalesce(sesion, id::text)) canal from vis
          where canal <> 'Interno' order by coalesce(sesion, id::text), creado_en) s group by canal) x), '[]'),
    'campanas', coalesce((select jsonb_agg(jsonb_build_object('campana', campana, 'visitas', n) order by n desc) from (
        select campana, count(*) n from vis where campana is not null group by campana) x), '[]'),
    'referentes', coalesce((select jsonb_agg(jsonb_build_object('referente', referente, 'visitas', n) order by n desc) from (
        select referente, count(*) n from vis where referente is not null and canal not in ('Interno') group by referente order by 2 desc limit 10) x), '[]'),
    'botones_whatsapp', coalesce((select jsonb_agg(jsonb_build_object('pagina', pagina, 'cta', cta, 'clics', n) order by n desc) from (
        select pagina, cta, count(*) n from ev where tipo = 'whatsapp' group by pagina, cta order by 3 desc limit 15) x), '[]'),
    'primer_evento', (select min(creado_en) from public.web_eventos),
    'estado', coalesce((select jsonb_agg(jsonb_build_object('url', url, 'ok', ok, 'codigo', codigo, 'ms', ms, 'revisado_en', revisado_en,
                 'caidas_7d', (select count(*) from public.web_estado e2 where e2.url = u.url and not e2.ok and e2.revisado_en > now() - interval '7 days'),
                 'revisiones_7d', (select count(*) from public.web_estado e2 where e2.url = u.url and e2.revisado_en > now() - interval '7 days')) order by url)
               from (select distinct on (url) * from public.web_estado order by url, revisado_en desc) u), '[]')
  ) into r;
  -- Contactos que dejó la web (formularios): si las tablas existen
  if to_regclass('public.leads') is not null then
    execute 'select count(*) from public.leads where created_at >= $1' into v_n using desde;
    r := r || jsonb_build_object('formularios_calendario', v_n);
  end if;
  if to_regclass('public.curso_inscripciones') is not null then
    execute 'select count(*) from public.curso_inscripciones where creado_en >= $1' into v_n using desde;
    r := r || jsonb_build_object('inscripciones_curso', v_n);
  end if;
  return r;
end $$;
revoke all on function public.web_resumen(int) from public, anon;
grant execute on function public.web_resumen(int) to authenticated;

-- Limpieza: los eventos de más de 13 meses no hacen falta (los corre n8n o a mano).
create or replace function public.web_limpiar() returns void
language sql security definer set search_path = public as $$
  delete from public.web_eventos where creado_en < now() - interval '13 months';
  delete from public.web_estado where revisado_en < now() - interval '90 days';
$$;
revoke all on function public.web_limpiar() from public, anon, authenticated;
grant execute on function public.web_limpiar() to service_role;

-- ── Consola · Cursos: el fundador puede abrir los comprobantes y el material ─
-- (solo lectura, solo esos dos buckets privados, solo el super-admin)
do $$ begin
  if to_regclass('storage.objects') is not null then
    execute 'drop policy if exists consola_fundador_curso on storage.objects';
    execute $p$create policy consola_fundador_curso on storage.objects for select to authenticated
             using (bucket_id in ('comprobantes-curso', 'material-curso') and public.soy_superadmin())$p$;
  end if;
end $$;
