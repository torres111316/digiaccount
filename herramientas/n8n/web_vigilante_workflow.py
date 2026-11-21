"""Flujo n8n «Web · Vigilante de digiaccount.io».
Cada 30 minutos pide las páginas principales, anota código y tiempo en web_estado
(sql/web_metricas.sql) y avisa a Luis por Telegram SOLO cuando una página cambia
de estado (se cae o vuelve). Una vez al día limpia lo viejo (web_limpiar).
Uso: python web_vigilante_workflow.py > web_vigilante_workflow.json"""
import json, sys
SUPA = 'https://esnicjnuymqgktqoueyq.supabase.co'
CRED_SUPA = {'supabaseApi': {'id': '6HTJ7SkRWU2wYkmo', 'name': 'Supabase account'}}
CRED_TG = {'telegramApi': {'id': 'bHEGSP3YFkRPQHsE', 'name': 'Telegram Bot Asesor'}}
REVISAR = r"""// Pide cada página y mide cuánto tarda. 3xx/4xx/5xx o sin respuesta = caída.
const URLS = ['https://digiaccount.io/', 'https://digiaccount.io/software/', 'https://digiaccount.io/curso/', 'https://digiaccount.io/recursos/', 'https://app.digiaccount.io/'];
const memo = $getWorkflowStaticData('global');
memo.estado = memo.estado || {};
const filas = [], cambios = [];
for (const url of URLS) {
  const t0 = Date.now();
  let codigo = null;
  try {
    const r = await this.helpers.httpRequest({ url, method: 'GET', returnFullResponse: true, ignoreHttpStatusErrors: true, timeout: 20000, headers: { 'User-Agent': 'DigiAccount-vigilante' } });
    codigo = r.statusCode;
  } catch (e) { codigo = null; }
  const ms = Date.now() - t0;
  const ok = codigo !== null && codigo >= 200 && codigo < 300;
  filas.push({ url, codigo, ms: codigo === null ? null : ms, ok });
  const antes = memo.estado[url];
  if (antes !== undefined && antes !== ok) cambios.push({ url, ok, codigo });
  memo.estado[url] = ok;
}
const texto = cambios.length ? cambios.map((c) => (c.ok ? '✅ <b>Volvió</b> ' : '🔴 <b>Se cayó</b> ') + c.url + (c.ok ? '' : ' (' + (c.codigo || 'sin respuesta') + ')')).join('\n') : '';
const limpiar = !memo.limpio || memo.limpio !== new Date().toISOString().slice(0, 10);
if (limpiar) memo.limpio = new Date().toISOString().slice(0, 10);
return [{ json: { filas, texto, limpiar } }];"""
nodes = [
 {'name': 'Cada 30 minutos', 'type': 'n8n-nodes-base.scheduleTrigger', 'typeVersion': 1.2, 'position': [0, 0],
  'parameters': {'rule': {'interval': [{'field': 'minutes', 'minutesInterval': 30}]}}},
 {'name': 'Revisar páginas', 'type': 'n8n-nodes-base.code', 'typeVersion': 2, 'position': [220, 0], 'parameters': {'jsCode': REVISAR}},
 {'name': 'Anotar estado', 'type': 'n8n-nodes-base.httpRequest', 'typeVersion': 4.4, 'position': [440, 0], 'credentials': CRED_SUPA, 'onError': 'continueRegularOutput',
  'parameters': {'method': 'POST', 'url': SUPA + '/rest/v1/web_estado', 'authentication': 'predefinedCredentialType', 'nodeCredentialType': 'supabaseApi',
                 'sendHeaders': True, 'headerParameters': {'parameters': [{'name': 'Prefer', 'value': 'return=minimal'}]},
                 'sendBody': True, 'specifyBody': 'json', 'jsonBody': "={{ JSON.stringify($('Revisar páginas').first().json.filas) }}", 'options': {}}},
 {'name': '¿Algo cambió?', 'type': 'n8n-nodes-base.if', 'typeVersion': 2.2, 'position': [660, 0],
  'parameters': {'conditions': {'options': {'version': 2, 'caseSensitive': True, 'typeValidation': 'loose'},
    'conditions': [{'id': 'c', 'leftValue': "={{ $('Revisar páginas').first().json.texto }}", 'rightValue': '', 'operator': {'type': 'string', 'operation': 'notEmpty', 'singleValue': True}}],
    'combinator': 'and'}, 'options': {}}},
 {'name': 'Avisar a Luis', 'type': 'n8n-nodes-base.telegram', 'typeVersion': 1.2, 'position': [880, -80], 'credentials': CRED_TG, 'onError': 'continueRegularOutput',
  'parameters': {'chatId': '924385022', 'text': "={{ '<b>🌐 Vigilante de la web</b>\n\n' + $('Revisar páginas').first().json.texto }}",
                 'additionalFields': {'appendAttribution': False, 'parse_mode': 'HTML', 'disable_web_page_preview': True}}},
 {'name': '¿Limpiar hoy?', 'type': 'n8n-nodes-base.if', 'typeVersion': 2.2, 'position': [880, 100],
  'parameters': {'conditions': {'options': {'version': 2, 'caseSensitive': True, 'typeValidation': 'loose'},
    'conditions': [{'id': 'l', 'leftValue': "={{ $('Revisar páginas').first().json.limpiar }}", 'rightValue': True, 'operator': {'type': 'boolean', 'operation': 'true', 'singleValue': True}}],
    'combinator': 'and'}, 'options': {}}},
 {'name': 'Limpiar lo viejo', 'type': 'n8n-nodes-base.httpRequest', 'typeVersion': 4.4, 'position': [1100, 100], 'credentials': CRED_SUPA, 'onError': 'continueRegularOutput',
  'parameters': {'method': 'POST', 'url': SUPA + '/rest/v1/rpc/web_limpiar', 'authentication': 'predefinedCredentialType', 'nodeCredentialType': 'supabaseApi',
                 'sendBody': True, 'specifyBody': 'json', 'jsonBody': '={}', 'options': {}}},
]
conn = {'Cada 30 minutos': {'main': [[{'node': 'Revisar páginas', 'type': 'main', 'index': 0}]]},
        'Revisar páginas': {'main': [[{'node': 'Anotar estado', 'type': 'main', 'index': 0}]]},
        'Anotar estado': {'main': [[{'node': '¿Algo cambió?', 'type': 'main', 'index': 0}, {'node': '¿Limpiar hoy?', 'type': 'main', 'index': 0}]]},
        '¿Algo cambió?': {'main': [[{'node': 'Avisar a Luis', 'type': 'main', 'index': 0}], []]},
        '¿Limpiar hoy?': {'main': [[{'node': 'Limpiar lo viejo', 'type': 'main', 'index': 0}], []]}}
json.dump({'name': 'Web · Vigilante de digiaccount.io', 'nodes': nodes, 'connections': conn, 'settings': {'executionOrder': 'v1'}}, sys.stdout, ensure_ascii=False, indent=1)
