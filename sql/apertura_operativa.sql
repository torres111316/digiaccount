-- ============================================================================
--  APERTURA OPERATIVA · Conexión con Tesorería (Bancos/Caja) y CxC / CxP
--
--  1) `apertura_sincronizar_tesoreria(p_empresa)`:
--     Cuando la apertura está CERRADA, actualiza `cuentas_tesoreria.saldo_inicial`
--     para cada banco o caja cuya subcuenta (`cuenta_contable`, ej. 1.1.1.03.01 /
--     1.1.1.01.01) tenga partidas cargadas en `apertura_partidas`.
--     · Cuenta en Bs: usa sum(debe - haber).
--     · Cuenta en divisa (USD/EUR/USDT): usa sum(monto_divisa con signo) si está
--       cargado; si no trae monto_divisa no toca el saldo para no mezclar monedas.
--
--  2) `contab_doc_de_movimiento(m)` (extensión de contabilidad_11_tesoreria.sql):
--     Además de buscar en `facturas` y `libro_fiscal`, busca en `apertura_partidas`
--     (de una apertura CERRADA, grupo 'cxc' para ingresos / 'cxp' para egresos)
--     cuando el movimiento de Tesorería referencia un documento de apertura.
--     Así, al cobrar o pagar una factura pendiente al corte, el motor contable
--     cancela automáticamente 1.1.2.01 (CxC) o 2.1.1.01 (CxP), aplica abonos
--     parciales, anticipos y diferencial cambiario.
--
--  Ejecutar en: Supabase SQL Editor (una sola vez). Idempotente.
-- ============================================================================

-- ── 1 · Sincronizar saldos iniciales de Tesorería desde la Apertura cerrada ─
create or replace function public.apertura_sincronizar_tesoreria(p_empresa uuid)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_ap  apertura;
  v_cta record;
  v_val numeric;
  v_cnt int := 0;
begin
  if not (public.soy_superadmin() or p_empresa in (select public.mis_empresas())) then
    return jsonb_build_object('ok', false, 'motivo', 'Esa empresa no es de tu cuenta.');
  end if;

  select * into v_ap from public.apertura where empresa_id = p_empresa;
  if not found or v_ap.estado <> 'cerrada' then
    return jsonb_build_object('ok', true, 'actualizadas', 0);
  end if;

  for v_cta in
    select id, moneda, cuenta_contable
      from public.cuentas_tesoreria
     where empresa_id = p_empresa
       and coalesce(trim(cuenta_contable), '') <> ''
  loop
    if public.contab_es_divisa(v_cta.moneda) then
      select round(sum(case when debe > 0 then coalesce(monto_divisa, 0) else -coalesce(monto_divisa, 0) end), 2)
        into v_val
        from public.apertura_partidas
       where empresa_id = p_empresa
         and cuenta_contable = v_cta.cuenta_contable
         and monto_divisa is not null;
    else
      select round(sum(debe - haber), 2)
        into v_val
        from public.apertura_partidas
       where empresa_id = p_empresa
         and cuenta_contable = v_cta.cuenta_contable;
    end if;

    if v_val is not null then
      update public.cuentas_tesoreria
         set saldo_inicial = v_val
       where id = v_cta.id;
      v_cnt := v_cnt + 1;
    end if;
  end loop;

  return jsonb_build_object('ok', true, 'actualizadas', v_cnt);
end;
$$;

grant execute on function public.apertura_sincronizar_tesoreria(uuid) to authenticated;


-- ── 2 · Reconocer documentos CxC / CxP de Apertura en el motor de Tesorería ─
create or replace function public.contab_doc_de_movimiento(m public.movimientos_tesoreria,
  out tabla text, out id uuid, out total_bs numeric, out total_usd numeric, out tasa numeric)
language plpgsql stable set search_path = public, pg_temp as $$
declare
  ref text := upper(trim(coalesce(m.factura_ref, '')));
  f facturas;
  l libro_fiscal;
  ap_p apertura_partidas;
begin
  if ref = '' then return; end if;
  if m.tipo = 'ingreso' then
    select * into f from facturas x
     where x.empresa_id = m.empresa_id and coalesce(x.tipo, 'venta') = 'venta' and upper(coalesce(x.tipo_doc, 'FV')) <> 'NC'
       and upper(trim(coalesce(x.numero, ''))) = ref and coalesce(x.estado, '') !~* 'anulad'
     order by (coalesce(trim(m.tercero_nombre), '') <> '' and upper(trim(x.cliente_nombre)) = upper(trim(m.tercero_nombre))) desc
     limit 1;
    if found then
      tabla := 'facturas'; id := f.id;
      total_bs := round(coalesce(f.subtotal, 0) + coalesce(f.iva, 0) + coalesce(f.igtf_monto, 0), 2);
      if upper(coalesce(f.moneda, 'BS')) = 'USD' and coalesce(f.total_usd, 0) > 0 and coalesce(f.tasa, 0) > 0 then
        total_usd := f.total_usd; tasa := f.tasa;
      end if;
      return;
    end if;
  end if;
  select * into l from libro_fiscal x
   where x.empresa_id = m.empresa_id and x.tipo = case when m.tipo = 'ingreso' then 'venta' else 'compra' end
     and upper(trim(coalesce(x.numero_factura, ''))) = ref and coalesce(x.tercero_nombre, '') !~* 'anulad'
   order by (coalesce(trim(m.tercero_rif), '') <> '' and upper(regexp_replace(coalesce(x.tercero_rif, ''), '[\s.\-]', '', 'g')) = upper(regexp_replace(m.tercero_rif, '[\s.\-]', '', 'g'))) desc,
            (coalesce(trim(m.tercero_nombre), '') <> '' and upper(trim(x.tercero_nombre)) = upper(trim(m.tercero_nombre))) desc
   limit 1;
  if found then
    tabla := 'libro_fiscal'; id := l.id;
    total_bs := round(coalesce(l.base, 0) + coalesce(l.exento, 0) + greatest(coalesce(l.iva, 0), 0)
                      + case when l.tipo = 'venta' then greatest(coalesce(l.igtf, 0), 0) else 0 end, 2);
    if upper(coalesce(l.moneda, 'BS')) = 'USD' and coalesce(l.total_usd, 0) > 0 and coalesce(l.tasa, 0) > 0 then
      total_usd := l.total_usd; tasa := l.tasa;
    end if;
    return;
  end if;

  -- Respaldo: documentos pendientes cargados en la Apertura cerrada (CxC / CxP)
  select p.* into ap_p
    from apertura_partidas p
    join apertura a on a.empresa_id = p.empresa_id and a.estado = 'cerrada'
   where p.empresa_id = m.empresa_id
     and p.grupo = case when m.tipo = 'ingreso' then 'cxc' else 'cxp' end
     and upper(trim(coalesce(p.documento, ''))) = ref
   order by (coalesce(trim(m.tercero_rif), '') <> '' and upper(regexp_replace(coalesce(p.tercero_rif, ''), '[\s.\-]', '', 'g')) = upper(regexp_replace(m.tercero_rif, '[\s.\-]', '', 'g'))) desc,
            (coalesce(trim(m.tercero_nombre), '') <> '' and upper(trim(p.tercero_nombre)) = upper(trim(m.tercero_nombre))) desc
   limit 1;
  if found then
    tabla := 'apertura_partidas'; id := ap_p.id;
    total_bs := round(case when m.tipo = 'ingreso' then coalesce(ap_p.debe, 0) else coalesce(ap_p.haber, 0) end, 2);
    if upper(coalesce(ap_p.moneda, 'VES')) <> 'VES' and coalesce(ap_p.monto_divisa, 0) > 0 and coalesce(ap_p.tasa, 0) > 0 then
      total_usd := ap_p.monto_divisa; tasa := ap_p.tasa;
    end if;
  end if;
end $$;
