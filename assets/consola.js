/* CONSOLA DEL FUNDADOR · pestañas «Sitio web» y «Cursos» (21/11/2026).

   Solo las usa el super-admin (las abre el Panel del Fundador). Leen:
     · Sitio web → rpc web_resumen(días)            (sql/web_metricas.sql)
     · Cursos    → curso_ediciones / curso_inscripciones (sql/curso_inscripciones.sql)
   Ninguna toca datos de las cuentas de clientes. Lo único que escribe es la
   edición activa del curso (fecha, lugar, precios, grupo). Aprobar o rechazar
   un pago abre la misma página de n8n que los enlaces de Telegram, que es la
   que confirma, cambia el estado y envía el correo. */
(function () {
  'use strict';
  const $ = (id) => document.getElementById(id);
  const esc = (s) => String(s == null ? '' : s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
  const toast = (m, t) => { if (window.toast) window.toast(m, t); };
  const num = (n) => Number(n || 0).toLocaleString('es-VE');
  const usd = (n) => '$' + Number(n || 0).toLocaleString('es-VE', { minimumFractionDigits: 0, maximumFractionDigits: 2 });
  const iconos = () => { if (window.lucide) window.lucide.createIcons(); };
  const vacio = (t) => '<p class="consola-nota">' + t + '</p>';
  const hace = (iso) => {
    const min = Math.round((Date.now() - new Date(iso).getTime()) / 60000);
    if (min < 1) return 'hace un momento';
    if (min < 60) return 'hace ' + min + ' min';
    const h = Math.round(min / 60);
    return h < 48 ? 'hace ' + h + ' h' : 'hace ' + Math.round(h / 24) + ' días';
  };
  const nombrePagina = (p) => (p === '/' ? 'Inicio' : esc(p));
  const fechaCorta = (iso) => new Date(iso).toLocaleDateString('es-VE', { day: '2-digit', month: 'short' });
  const hoyCaracas = () => new Date(Date.now() - 4 * 3600000).toISOString().slice(0, 10);

  /* Lista con barras: [{etiqueta, valor, extra}] */
  function barras(filas, sufijo) {
    if (!filas.length) return vacio('Todavía no hay datos.');
    const max = Math.max.apply(null, filas.map((f) => f.valor)) || 1;
    return filas.map((f) => '<div class="consola-fila"><div class="cf-top"><span>' + f.etiqueta + '</span><strong>' + num(f.valor)
      + (sufijo ? ' <small>' + sufijo + '</small>' : '') + (f.extra ? ' <small>' + f.extra + '</small>' : '') + '</strong></div>'
      + '<div class="cf-barra"><i style="width:' + Math.max(2, Math.round(100 * f.valor / max)) + '%"></i></div></div>').join('');
  }

  /* ═══ SITIO WEB ═══════════════════════════════════════════════════════ */
  let dias = 30;
  async function cargarWeb() {
    if (!window.sb || !window.__ES_FUNDADOR) return;
    const { data: r, error } = await window.sb.rpc('web_resumen', { p_dias: dias });
    if (error) {
      $('webEstado').innerHTML = vacio('Falta correr <code>sql/web_metricas.sql</code> en Supabase. (' + esc(error.message) + ')');
      return;
    }
    $('webDesde').textContent = r.primer_evento ? 'Midiendo desde el ' + new Date(r.primer_evento).toLocaleDateString('es-VE') : 'Aún no se ha registrado ninguna visita';
    $('webKpiHoy').textContent = num(r.sesiones_hoy);
    $('webKpiHoySub').textContent = num(r.visitas_hoy) + ' páginas vistas hoy';
    $('webKpiSes').textContent = num(r.sesiones);
    $('webKpiSesSub').textContent = num(r.visitas) + ' páginas vistas' + (r.movil_pct != null ? ' · ' + r.movil_pct + ' % desde el teléfono' : '');
    $('webKpiWa').textContent = num(r.whatsapp);
    const fCal = r.formularios_calendario || 0, fCur = r.inscripciones_curso || 0;
    $('webKpiForm').textContent = num(fCal + fCur);
    $('webKpiFormSub').textContent = fCal + ' del Calendario · ' + fCur + ' del curso';

    // Estado de cada página (lo anota n8n cada 30 min)
    $('webEstado').innerHTML = r.estado.length ? r.estado.map((e) => {
      const nombre = e.url.replace(/^https:\/\//, '').replace(/\/$/, '');
      const disp = e.revisiones_7d ? Math.round(100 * (e.revisiones_7d - e.caidas_7d) / e.revisiones_7d) : null;
      return '<div class="consola-estado"><span class="ce-punto ' + (e.ok ? 'ok' : 'mal') + '"></span><div><strong>' + esc(nombre) + '</strong>'
        + '<small>' + (e.ok ? 'En línea · ' + e.ms + ' ms' : 'Caída (' + (e.codigo || 'sin respuesta') + ')') + ' · revisada ' + hace(e.revisado_en)
        + (disp != null ? ' · ' + disp + ' % en 7 días' : '') + '</small></div></div>';
    }).join('') : vacio('El vigilante de n8n todavía no ha hecho su primera revisión.');

    // Visitantes por día (barras verticales)
    const pd = r.por_dia || [];
    const maxD = Math.max.apply(null, pd.map((d) => d.sesiones).concat([1]));
    $('webDias').innerHTML = pd.length ? pd.map((d) => '<div class="cb-col" title="' + fechaCorta(d.dia + 'T12:00') + ': ' + d.sesiones + ' visitantes · ' + d.visitas + ' páginas">'
      + '<span style="height:' + Math.max(3, Math.round(100 * d.sesiones / maxD)) + '%"></span><small>' + new Date(d.dia + 'T12:00').getDate() + '</small></div>').join('')
      : vacio('Todavía no hay visitas registradas.');

    $('webCanales').innerHTML = barras((r.canales || []).map((c) => ({ etiqueta: esc(c.canal), valor: c.sesiones })), 'visitantes');
    $('webPaginas').innerHTML = barras((r.paginas || []).filter((p) => p.visitas).map((p) => ({ etiqueta: nombrePagina(p.pagina), valor: p.visitas, extra: p.whatsapp ? '· ' + p.whatsapp + ' a WhatsApp' : '' })));
    $('webBotones').innerHTML = barras((r.botones_whatsapp || []).map((b) => ({ etiqueta: nombrePagina(b.pagina) + ' <small>(' + esc(b.cta || 'botón') + ')</small>', valor: b.clics })), 'clics');
    const camp = (r.campanas || []).map((c) => ({ etiqueta: 'Campaña: ' + esc(c.campana), valor: c.visitas }))
      .concat((r.referentes || []).map((x) => ({ etiqueta: esc(x.referente), valor: x.visitas })));
    $('webCampanas').innerHTML = barras(camp);
    iconos();
  }
  window.cargarWebFundador = cargarWeb;
  const per = $('webPeriodo');
  if (per) per.querySelectorAll('button').forEach((b) => b.addEventListener('click', () => {
    per.querySelectorAll('button').forEach((x) => x.classList.toggle('active', x === b));
    dias = Number(b.dataset.d) || 30;
    cargarWeb();
  }));

  /* ═══ CURSOS ══════════════════════════════════════════════════════════ */
  const RESOLVER = 'https://n8n.digiaccount.io/webhook/curso-resolver';
  let edicion = null, inscripciones = [], filtro = 'todos', q = '';
  const TARIFA = { preventa: 'Preventa', cliente: 'Cliente de la firma', regular: 'Regular' };
  const ESTADO = { pendiente: ['Por verificar', '#b7791f', 'rgba(183,121,31,.12)'], aprobado: ['Aprobada', '#1c8f5a', 'rgba(28,143,90,.12)'], rechazado: ['Rechazada', '#c0392b', 'rgba(192,57,43,.12)'] };

  function lista() {
    return inscripciones.filter((i) => {
      if (filtro !== 'todos' && i.estado !== filtro) return false;
      if (q && (i.nombre + ' ' + i.correo + ' ' + i.whatsapp + ' ' + i.referencia + ' ' + (i.cedula || '') + ' ' + (i.empresa || '')).toLowerCase().indexOf(q) < 0) return false;
      return true;
    });
  }

  function pintarCursos() {
    const ok = inscripciones.filter((i) => i.estado === 'aprobado');
    $('curKpiOk').textContent = ok.length;
    $('curKpiOkSub').textContent = ok.filter((i) => i.tarifa === 'cliente').length + ' clientes de la firma';
    $('curKpiPend').textContent = inscripciones.filter((i) => i.estado === 'pendiente').length;
    $('curKpiUsd').textContent = usd(ok.reduce((t, i) => t + Number(i.monto_usd || 0), 0));
    if (edicion) {
      const preventa = edicion.preventa_hasta && hoyCaracas() <= edicion.preventa_hasta;
      $('curKpiPrecio').textContent = usd(preventa ? edicion.precio_preventa : edicion.precio);
      $('curKpiPrecioSub').textContent = preventa ? 'preventa hasta el ' + new Date(edicion.preventa_hasta + 'T12:00').toLocaleDateString('es-VE') : (edicion.preventa_hasta ? 'la preventa ya cerró' : 'sin preventa configurada');
    }
    const filas = lista();
    $('curBody').innerHTML = filas.length ? filas.map((i) => {
      const est = ESTADO[i.estado] || ESTADO.pendiente;
      const tel = String(i.whatsapp || '').replace(/\D/g, '').replace(/^0/, '58');
      const pago = (i.metodo === 'binance' ? 'Binance' : 'Pago móvil') + ' · Ref. ' + esc(i.referencia)
        + (i.monto_pagado ? '<br><small>dice: ' + esc(i.monto_pagado) + '</small>' : '');
      const acciones = (i.comprobante ? '<button class="btn btn-ghost btn-sm" data-comp="' + esc(i.comprobante) + '" title="Ver comprobante"><i data-lucide="paperclip"></i></button>' : '')
        + (i.estado === 'pendiente'
          ? '<a class="btn btn-sm btn-primary" target="_blank" rel="noopener" data-resolver href="' + RESOLVER + '?id=' + i.id + '&t=' + i.token + '&a=ok">Aprobar</a>'
            + '<a class="btn btn-sm btn-ghost" target="_blank" rel="noopener" data-resolver href="' + RESOLVER + '?id=' + i.id + '&t=' + i.token + '&a=no">Rechazar</a>' : '');
      return '<tr><td>' + i.id + '</td><td>' + fechaCorta(i.creado_en) + '</td>'
        + '<td><strong>' + esc(i.nombre) + '</strong>' + (i.empresa ? '<br><small>' + esc(i.empresa) + '</small>' : '') + (i.cliente_firma ? '<br><small style="color:#b7791f">dice ser cliente de la firma</small>' : '') + '</td>'
        + '<td><a href="https://wa.me/' + tel + '" target="_blank" rel="noopener">' + esc(i.whatsapp) + '</a><br><small>' + esc(i.correo) + '</small></td>'
        + '<td class="num">' + usd(i.monto_usd) + '<br><small>' + (TARIFA[i.tarifa] || '') + '</small></td>'
        + '<td>' + pago + '</td><td>' + esc(i.origen || '—') + '</td>'
        + '<td><span class="role-badge" style="background:' + est[2] + ';color:' + est[1] + ';">' + est[0] + '</span></td>'
        + '<td><div style="display:flex;gap:6px;white-space:nowrap;">' + acciones + '</div></td></tr>';
    }).join('') : '<tr><td colspan="9" style="text-align:center;padding:28px;color:var(--fg-muted);">' + (inscripciones.length ? 'Sin inscripciones que coincidan' : 'Todavía no hay inscripciones') + '</td></tr>';
    $('curShown').textContent = filas.length;
    iconos();
  }

  function llenarFormulario() {
    const f = $('curEdForm');
    if (!f || !edicion) return;
    $('curEdId').textContent = '· ' + edicion.id;
    ['nombre', 'fecha', 'hora', 'lugar', 'preventa_hasta', 'precio', 'precio_preventa', 'precio_cliente', 'grupo_whatsapp']
      .forEach((k) => { if (f[k]) f[k].value = edicion[k] == null ? '' : edicion[k]; });
  }

  async function cargarCursos() {
    if (!window.sb || !window.__ES_FUNDADOR) return;
    const { data: ed, error } = await window.sb.from('curso_ediciones').select('*').eq('activa', true).maybeSingle();
    if (error) { toast('No pude leer el curso: ' + error.message, 'error'); return; }
    edicion = ed;
    if (!ed) { $('curBody').innerHTML = '<tr><td colspan="9" style="text-align:center;padding:28px;">No hay una edición activa.</td></tr>'; return; }
    llenarFormulario();
    const { data: ins, error: e2 } = await window.sb.from('curso_inscripciones').select('*').eq('edicion_id', ed.id).order('creado_en', { ascending: false });
    if (e2) { toast('No pude leer las inscripciones: ' + e2.message, 'error'); return; }
    inscripciones = ins || [];
    pintarCursos();
  }
  window.cargarCursosFundador = cargarCursos;

  const form = $('curEdForm');
  if (form) form.addEventListener('submit', async (e) => {
    e.preventDefault();
    if (!edicion) return;
    const v = (k) => (form[k].value || '').trim();
    const cambios = { nombre: v('nombre') || edicion.nombre, fecha: v('fecha') || null, hora: v('hora') || edicion.hora, lugar: v('lugar') || null,
      preventa_hasta: v('preventa_hasta') || null, grupo_whatsapp: v('grupo_whatsapp') || null };
    ['precio', 'precio_preventa', 'precio_cliente'].forEach((k) => { if (v(k) !== '') cambios[k] = Number(v(k)); });
    if (cambios.grupo_whatsapp && !/^https:\/\/chat\.whatsapp\.com\//.test(cambios.grupo_whatsapp)) return toast('El enlace del grupo debe empezar por https://chat.whatsapp.com/', 'error');
    if (cambios.fecha && cambios.preventa_hasta && cambios.preventa_hasta > cambios.fecha) return toast('La preventa no puede cerrar después del curso', 'error');
    const { error } = await window.sb.from('curso_ediciones').update(cambios).eq('id', edicion.id);
    if (error) return toast('No se guardó: ' + error.message, 'error');
    toast('Curso actualizado. La landing ya muestra los datos nuevos.', 'success');
    cargarCursos();
  });

  const cf = $('curFiltros');
  if (cf) cf.querySelectorAll('button').forEach((b) => b.addEventListener('click', () => {
    cf.querySelectorAll('button').forEach((x) => x.classList.toggle('active', x === b));
    filtro = b.dataset.f; pintarCursos();
  }));
  const cs = $('curSearch');
  if (cs) cs.addEventListener('input', () => { q = cs.value.trim().toLowerCase(); pintarCursos(); });

  const body = $('curBody');
  if (body) body.addEventListener('click', async (e) => {
    const comp = e.target.closest('[data-comp]');
    if (comp) {
      const { data, error } = await window.sb.storage.from('comprobantes-curso').createSignedUrl(comp.dataset.comp, 300);
      if (error || !data) return toast('No pude abrir el comprobante' + (error ? ': ' + error.message : ''), 'error');
      window.open(data.signedUrl, '_blank', 'noopener');
      return;
    }
    // Al volver de la página de aprobar/rechazar, la lista se refresca sola.
    if (e.target.closest('[data-resolver]')) window.addEventListener('focus', () => cargarCursos(), { once: true });
  });

  const exp = $('curExportBtn');
  if (exp) exp.addEventListener('click', () => {
    const filas = lista();
    if (!filas.length) return toast('No hay inscripciones para exportar', 'info');
    const t = [['#', 'Fecha', 'Nombre', 'Cédula', 'Empresa', 'WhatsApp', 'Correo', 'Tarifa', 'Monto USD', 'Método', 'Referencia', 'Origen', 'Estado']];
    filas.forEach((i) => t.push([i.id, i.creado_en.slice(0, 10), i.nombre, i.cedula || '', i.empresa || '', i.whatsapp, i.correo, TARIFA[i.tarifa] || '', i.monto_usd,
      i.metodo === 'binance' ? 'Binance' : 'Pago móvil', i.referencia, i.origen || '', (ESTADO[i.estado] || [''])[0]]));
    const csv = t.map((r) => r.map((x) => '"' + String(x).replace(/"/g, '""') + '"').join(';')).join('\r\n');
    const a = document.createElement('a');
    a.href = URL.createObjectURL(new Blob(['﻿' + csv], { type: 'text/csv;charset=utf-8' }));
    a.download = 'inscripciones-' + (edicion ? edicion.id : 'curso') + '.csv';
    document.body.appendChild(a); a.click(); a.remove();
  });
})();
