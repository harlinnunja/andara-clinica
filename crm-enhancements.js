/* Extensión ANDARA CRM. Requiere el SQL de supabase-advanced.sql. */
(function () {
  'use strict';
  var $ = function (selector, root) { return (root || document).querySelector(selector); };
  var $$ = function (selector, root) { return Array.prototype.slice.call((root || document).querySelectorAll(selector)); };
  var supa = window.andaraSupabase;
  var ext = { attentions: [], batches: [], movements: [], claims: [], campaigns: [], obligations: [], appointments: [], loyalty: [], orders: [], orderItems: [], catalog: [] };
  var liveChannel = null;
  var refreshTimer = null;
  var pendingWeight = null;
  var baseRenderAll = window.renderAll;
  var baseShowView = window.showView;
  var baseSave = window.save;
  var baseOpenCRM = window.openCRM;
  var baseLoadDB = window.loadDB;
  var baseClientDetail = window.clientDetail;
  var baseOpenPurchase = window.openPurchase;

  function html(value) { return esc(String(value == null ? '' : value)); }
  function money(value) { return 'S/ ' + Number(value || 0).toFixed(2); }
  function todayISO() { return new Date().toISOString().slice(0, 10); }
  function dateLabel(value) { return value ? new Date(String(value).slice(0, 10) + 'T12:00:00').toLocaleDateString('es-PE') : '—'; }
  function notify(text) { toast(text); }
  function fail(error) { throw new Error((error && error.message) || 'No se pudo guardar el cambio en Supabase.'); }
  function isManager() { return currentRole === 'admin' || currentRole === 'operador'; }
  function ownerName(id) { var c = db.clients.find(function (x) { return x.id === id; }); return c ? c.name : '—'; }
  function loyaltyPoints(ownerId) { var row = ext.loyalty.find(function (x) { return x.propietario_id === ownerId; }); return row ? Number(row.puntos) : 0; }
  function petName(id) { var p = petBy(id); return p ? p.name : '—'; }
  function byRoleButton(text, action, adminOnly) {
    return (adminOnly && currentRole !== 'admin') || (!adminOnly && !isManager()) ? '' :
      '<button class="btn small" type="button" data-extra-action="' + action + '">' + text + '</button>';
  }
  function ensureActionButton(selector, action, label) {
    var host = $(selector);
    if (!host || host.querySelector('[data-extra-action="' + action + '"]') || !isManager()) return;
    host.insertAdjacentHTML('beforeend', '<button class="btn small" type="button" data-extra-action="' + action + '">' + label + '</button>');
  }
  function statusBadge(value, tone) { return '<span class="badge ' + (tone || '') + '">' + html(value) + '</span>'; }
  function dueLabel(date) {
    if (!date) return '';
    var d = new Date(String(date).slice(0, 10) + 'T12:00:00');
    var now = new Date(todayISO() + 'T12:00:00');
    return d < now ? statusBadge('Vencido', 'red') : '';
  }
  function nextBusinessDate(date, days) {
    var d = new Date(String(date).slice(0, 10) + 'T12:00:00');
    var count = 0;
    while (count < Number(days) && count < 15) {
      d.setDate(d.getDate() + 1);
      if (d.getDay() !== 0 && d.getDay() !== 6) count += 1;
    }
    return d.toISOString().slice(0, 10);
  }
  function consented(c, channel) {
    var consent = c.consents || {};
    var text = String(consent.channel || '').toLowerCase();
    if (!(consent.commercial || consent.promotions || consent.news)) return false;
    if (channel === 'WhatsApp') return text.indexOf('whatsapp') >= 0;
    if (channel === 'Correo electrónico') return text.indexOf('correo') >= 0;
    if (channel === 'Llamada') return text.indexOf('llamada') >= 0;
    return false;
  }
  function rfm(client) {
    var sales = db.sales.filter(function (s) { return s.clientId === client.id; });
    var services = (client.pets || []).reduce(function (a, p) { return a.concat(p.services || []); }, []);
    var dates = sales.map(function (s) { return s.date; }).concat(services.map(function (s) { return s.date; })).filter(Boolean).sort();
    var last = dates.length ? new Date(dates[dates.length - 1] + 'T12:00:00') : null;
    var days = last ? Math.floor((new Date(todayISO() + 'T12:00:00') - last) / 86400000) : 9999;
    var frequency = Math.max(sales.length, services.length);
    var monetary = sales.reduce(function (sum, s) { return sum + Number(s.total || s.amount || 0); }, 0);
    var r = days <= 30 ? 5 : days <= 60 ? 4 : days <= 90 ? 3 : days <= 180 ? 2 : 1;
    var f = frequency >= 8 ? 5 : frequency >= 5 ? 4 : frequency >= 3 ? 3 : frequency >= 1 ? 2 : 1;
    var m = monetary >= 1500 ? 5 : monetary >= 800 ? 4 : monetary >= 350 ? 3 : monetary > 0 ? 2 : 1;
    var score = r + f + m;
    var segment = score >= 12 ? 'Leal / alto valor' : days > 90 ? 'En riesgo' : frequency <= 1 ? 'Nuevo' : 'Regular';
    return { recency: days, frequency: frequency, monetary: monetary, score: score, segment: segment };
  }
  function selectedSegment(segment) {
    return db.clients.filter(function (c) {
      if (segment === 'Frecuentes') return rfm(c).frequency >= 3;
      if (segment === 'En riesgo') return rfm(c).segment === 'En riesgo';
      if (segment === 'Nuevos') return rfm(c).segment === 'Nuevo';
      if (segment === 'Vacuna próxima') return (c.pets || []).some(function (p) {
        return (p.services || []).some(function (s) { return s.nextDate && s.nextDate >= todayISO() && s.nextDate <= new Date(Date.now() + 30 * 86400000).toISOString().slice(0, 10); });
      });
      return true;
    });
  }
  function loadExtraData() {
    return Promise.all([
      supa.from('crm_atenciones').select('*').order('fecha', { ascending: false }),
      supa.from('crm_inventory_batches').select('*').order('vence', { ascending: true }),
      supa.from('crm_inventory_movements').select('*').order('created_at', { ascending: false }),
      supa.from('crm_reclamos').select('*').order('fecha_recepcion', { ascending: false }),
      supa.from('crm_campanas').select('*').order('created_at', { ascending: false }),
      supa.from('crm_compromisos_financieros').select('*').order('fecha_vencimiento', { ascending: true }),
      supa.from('crm_appointments').select('*').order('date', { ascending: true }),
      supa.from('crm_loyalty_accounts').select('*'),
      supa.from('petshop_orders').select('*').order('created_at', { ascending: false }),
      supa.from('petshop_order_items').select('*'),
      supa.from('petshop_catalog').select('*').order('tipo_producto').order('nombre')
    ]).then(function (results) {
      var labels = ['atenciones', 'lotes', 'movimientos', 'reclamos', 'campañas', 'compromisos', 'citas', 'puntos de fidelidad', 'pedidos PET SHOP', 'productos de pedidos', 'catálogo de farmacia'];
      for (var i = 0; i < results.length; i += 1) {
        if (results[i].error) throw new Error('Falta aplicar la ampliación de Supabase (' + labels[i] + '): ' + results[i].error.message);
      }
      ext.attentions = results[0].data || [];
      ext.batches = results[1].data || [];
      ext.movements = results[2].data || [];
      ext.claims = results[3].data || [];
      ext.campaigns = results[4].data || [];
      ext.obligations = results[5].data || [];
      ext.appointments = results[6].data || [];
      ext.loyalty = results[7].data || [];
      ext.orders = results[8].data || [];
      ext.orderItems = results[9].data || [];
      ext.catalog = results[10].data || [];
      renderExtras();
    }).catch(function (error) {
      var box = $('#extraSetupNotice');
      if (box) {
        box.hidden = false;
        box.textContent = 'Hay que aplicar supabase-advanced.sql en Supabase antes de usar los nuevos módulos. Detalle: ' + error.message;
      }
    });
  }
  function reloadAll() {
    return baseLoadDB().then(function (fresh) { db = fresh; return loadExtraData(); }).then(function () { window.renderAll(); });
  }
  function stopLive() {
    if (liveChannel) supa.removeChannel(liveChannel);
    liveChannel = null;
  }
  function startLive() {
    if (liveChannel) return;
    liveChannel = supa.channel('andara-crm-live')
      .on('postgres_changes', { event: '*', schema: 'public', table: 'crm_atenciones' }, scheduleRefresh)
      .on('postgres_changes', { event: '*', schema: 'public', table: 'crm_inventory_batches' }, scheduleRefresh)
      .on('postgres_changes', { event: '*', schema: 'public', table: 'crm_reclamos' }, scheduleRefresh)
      .on('postgres_changes', { event: '*', schema: 'public', table: 'crm_campanas' }, scheduleRefresh)
      .on('postgres_changes', { event: '*', schema: 'public', table: 'crm_compromisos_financieros' }, scheduleRefresh)
      .on('postgres_changes', { event: '*', schema: 'public', table: 'crm_loyalty_accounts' }, scheduleRefresh)
      .on('postgres_changes', { event: '*', schema: 'public', table: 'crm_loyalty_movements' }, scheduleRefresh)
      .on('postgres_changes', { event: '*', schema: 'public', table: 'crm_appointments' }, scheduleRefresh)
      .on('postgres_changes', { event: '*', schema: 'public', table: 'crm_records' }, scheduleRefresh)
      .on('postgres_changes', { event: '*', schema: 'public', table: 'petshop_orders' }, scheduleRefresh)
      .on('postgres_changes', { event: '*', schema: 'public', table: 'petshop_catalog' }, scheduleRefresh)
      .on('postgres_changes', { event: '*', schema: 'public', table: 'transacciones' }, scheduleRefresh)
      .on('postgres_changes', { event: '*', schema: 'public', table: 'propietarios' }, scheduleRefresh)
      .on('postgres_changes', { event: '*', schema: 'public', table: 'proveedores' }, scheduleRefresh)
      .subscribe();
  }
  function scheduleRefresh() {
    clearTimeout(refreshTimer);
    refreshTimer = setTimeout(function () {
      if (currentSession) reloadAll();
    }, 700);
  }

  function injectShell() {
    var nav = $('#nav');
    if (!nav) return;
    if (!$('#nav-atencion')) {
      nav.insertAdjacentHTML('beforeend',
        '<button data-view="atencion" id="nav-atencion"><span class="ico">✚</span><span class="nav-text">Atención</span></button>' +
        '<button data-view="tableros" id="nav-tableros"><span class="ico">▥</span><span class="nav-text">Tableros</span></button>');
    }
    if (!$('#nav-petshop')) nav.insertAdjacentHTML('beforeend', '<button data-view="pedidosPetshop" id="nav-petshop"><span class="ico">▣</span><span class="nav-text">Pedidos Pet Shop</span></button>');
    $('#nav-petshop').hidden = !isManager();
    if (!$('#nav-farmacia')) nav.insertAdjacentHTML('beforeend', '<button data-view="farmacia" id="nav-farmacia"><span class="ico">✚</span><span class="nav-text">Farmacia veterinaria</span></button>');
    $('#nav-farmacia').hidden = !isManager();
    var main = $('.main');
    if (!main) return;
    if (!$('#view-atencion')) main.insertAdjacentHTML('beforeend', '<section class="view" id="view-atencion"></section>');
    if (!$('#view-tableros')) main.insertAdjacentHTML('beforeend', '<section class="view" id="view-tableros"></section>');
    if (!$('#view-pedidosPetshop')) main.insertAdjacentHTML('beforeend', '<section class="view" id="view-pedidosPetshop"></section>');
    if (!$('#view-farmacia')) main.insertAdjacentHTML('beforeend', '<section class="view" id="view-farmacia"></section>');
    var marketing = $('#view-marketing');
    if (marketing) marketing.innerHTML = '<div class="page-head"><div><p class="eyebrow">Marketing responsable</p><h1>Marketing</h1><p>Propuestas por segmento; la aprobación es humana y el envío está desactivado.</p></div>' + byRoleButton('＋ Nueva propuesta', 'campaign-new') + '</div><div class="warning">Asistente de propuesta para demostración, basado en reglas y plantillas; no usa un servicio externo de IA ni genera diagnósticos o recetas. Las respuestas, conversiones y retorno se simulan y se identifican como simulación. No se envían mensajes.</div><div id="campaignComposer" style="margin:14px 0"></div><div class="table-card"><table><thead><tr><th>Campaña</th><th>Segmento / canal</th><th>Calendario</th><th>Aprobación</th><th>Resultados</th><th></th></tr></thead><tbody id="campaignRows"></tbody></table></div>';
    var inventory = $('#view-inventario');
    if (inventory && !$('#batchPanel')) inventory.insertAdjacentHTML('beforeend',
      '<section class="panel" id="batchPanel" style="margin-top:14px"><div class="panel-head"><h2>Lotes y caducidad</h2>' + byRoleButton('＋ Movimiento de lote', 'inventory-move') + '</div><div class="stats" id="batchStats"></div><div class="table-card"><table><thead><tr><th>Producto</th><th>Lote</th><th>Vence</th><th>Existencia</th><th>Costo</th><th>Estado</th></tr></thead><tbody id="batchRows"></tbody></table></div></section>');
    var claims = $('#view-reclamos');
    if (claims && !$('#claimCasePanel')) claims.insertAdjacentHTML('beforeend',
      '<section class="panel" id="claimCasePanel" style="margin-top:14px"><div class="panel-head"><div><h2>Reclamos y quejas</h2><small class="muted">Plazo calculado en días hábiles, máximo 15.</small></div>' + byRoleButton('＋ Registrar caso', 'claim-new') + '</div><div class="table-card"><table><thead><tr><th>Código / tipo</th><th>Cliente / mascota</th><th>Recepción / límite</th><th>Responsable</th><th>Estado</th><th>Respuesta / causa</th><th></th></tr></thead><tbody id="claimCaseRows"></tbody></table></div></section>');
    var providers = $('#view-proveedores');
    if (providers && !$('#supplierScoreNote')) providers.insertAdjacentHTML('beforeend',
      '<section class="panel" id="supplierScoreNote" style="margin-top:14px"><h2>Evaluación de proveedores</h2><p class="muted">Cumplimiento se calcula con fechas de entrega registradas; cuando falte la fecha de recepción, aparece como pendiente de evaluación.</p><div id="supplierScoreRows"></div></section>');
    var finance = $('#view-finanzas');
    if (finance && !$('#financeObligations')) finance.insertAdjacentHTML('beforeend',
      '<section class="panel" id="financeObligations" style="margin-top:14px"><div class="panel-head"><div><h2>Sueldos y compromisos</h2><small class="muted">Cuentas por pagar, por cobrar y sueldos.</small></div>' + byRoleButton('＋ Registrar compromiso', 'finance-new') + '</div><div class="stats" id="obligationStats"></div><div class="table-card"><table><thead><tr><th>Tipo / concepto</th><th>Tercero</th><th>Monto / pagado</th><th>Vencimiento</th><th>Estado</th><th></th></tr></thead><tbody id="obligationRows"></tbody></table></div></section>');
    var foot = $('.side-foot');
    if (foot) foot.textContent = 'Datos compartidos y guardados en Supabase.';
    var obsolete = document.body.innerText.indexOf('las imágenes no especifican campos');
    if (obsolete >= 0) {
      var p = Array.from(document.querySelectorAll('p')).find(function (x) { return x.textContent.toLowerCase().indexOf('las imágenes no especifican campos') >= 0; });
      if (p) p.remove();
    }
  }

  function renderAttention() {
    var section = $('#view-atencion');
    if (!section) return;
    var pets = db.clients.reduce(function (all, c) {
      return all.concat((c.pets || []).map(function (p) { return { pet: p, client: c }; }));
    }, []);
    var petOptions = pets.map(function (x) { return '<option value="' + html(x.pet.id) + '" data-owner="' + html(x.client.id) + '">' + html(x.pet.name) + ' · ' + html(x.client.name) + '</option>'; }).join('');
    var appointmentOptions = ext.appointments.filter(function (a) { return a.status === 'Confirmada' || a.status === 'Pendiente de confirmación'; })
      .map(function (a) { return '<option value="' + html(a.id) + '">' + html(a.code || 'Cita') + ' · ' + html(a.pet_name || a.petName || '') + ' · ' + html(a.date) + '</option>'; }).join('');
    var batchOptions = ext.batches.filter(function (b) { return Number(b.stock_actual) > 0; }).map(function (b) {
      var p = productBy(b.producto_id);
      return '<option value="' + html(b.id) + '" data-product="' + html(b.producto_id) + '">' + html(p ? p.name : 'Producto') + ' · ' + html(b.lote) + ' · ' + html(b.stock_actual) + ' disponibles</option>';
    }).join('');
    section.innerHTML = '<div class="page-head"><div><p class="eyebrow">Historia clínica e integración</p><h1>Atención</h1><p>Registra consulta, vacuna, desparasitación, peso y próxima dosis. El guardado integra historia, lote, finanzas y CRM en una transacción.</p></div></div>' +
      '<div class="warning" id="extraSetupNotice" hidden style="margin-bottom:12px"></div>' +
      '<div class="panel"><form id="attentionForm"><div class="form-grid">' +
      '<div class="field"><label>Propietario *</label><select name="propietario_id" required><option value="">Selecciona</option>' + db.clients.map(function (c) { return '<option value="' + html(c.id) + '">' + html(c.name) + '</option>'; }).join('') + '</select></div>' +
      '<div class="field"><label>Mascota *</label><select name="mascota_id" required><option value="">Selecciona</option>' + petOptions + '</select></div>' +
      '<div class="field"><label>Cita relacionada</label><select name="cita_id"><option value="">Sin cita</option>' + appointmentOptions + '</select></div>' +
      '<div class="field"><label>Fecha *</label><input name="fecha" type="date" value="' + todayISO() + '" required></div>' +
      '<div class="field"><label>Veterinario *</label><input name="veterinario" required maxlength="120"></div>' +
      '<div class="field"><label>Consultorio</label><input name="consultorio" maxlength="80"></div>' +
      '<div class="field"><label>Servicio *</label><select name="servicio" required><option>Consulta</option><option>Vacunación</option><option>Desparasitación</option><option>Control</option><option>Procedimiento</option><option>Otro</option></select></div>' +
      '<div class="field"><label>Peso actual (kg)</label><input name="peso_kg" type="number" min="0.01" step="0.001" placeholder="Ej. 4.250"></div>' +
      '<div class="field full"><label>Motivo de consulta *</label><textarea name="motivo" required></textarea></div>' +
      '<div class="field full"><label>Hallazgos y plan del profesional</label><textarea name="hallazgos" placeholder="Registro escrito por el personal veterinario. El asistente de marketing no genera diagnósticos ni recetas."></textarea></div>' +
      '<div class="field"><label>Vacuna aplicada</label><input name="vacuna_nombre" maxlength="120" placeholder="Nombre comercial o tipo"></div>' +
      '<div class="field"><label>Dosis</label><input name="vacuna_dosis" maxlength="80" placeholder="Ej. primera dosis"></div>' +
      '<div class="field"><label>Próxima dosis</label><input name="vacuna_proxima" type="date"></div>' +
      '<div class="field"><label>Desparasitación aplicada</label><input name="desparasitacion" maxlength="120"></div>' +
      '<div class="field full"><label>Lote usado (opcional; descuenta inventario)</label><select name="lote_id"><option value="">Sin descuento de producto</option>' + batchOptions + '</select></div>' +
      '<div class="field"><label>Cantidad del lote</label><input name="cantidad_lote" type="number" min="0.001" step="0.001" value="1"></div>' +
      '<div class="field"><label>Total de la atención (S/)</label><input name="total" type="number" min="0" step="0.01" value="0"></div>' +
      '<div class="field"><label>Pago recibido (S/)</label><input name="pagado" type="number" min="0" step="0.01" value="0"></div>' +
      '<div class="field"><label>Método de pago</label><select name="metodo_pago"><option>Efectivo</option><option>Tarjeta POS</option><option>Transferencia</option><option>Yape</option><option>Plin</option></select></div>' +
      '</div><div class="quick"><button class="btn primary" type="submit">Guardar atención integrada</button></div></form></div>' +
      '<section class="panel" style="margin-top:14px"><div class="panel-head"><h2>Atenciones recientes</h2><span class="badge">' + ext.attentions.length + '</span></div>' +
      '<div class="table-card"><table><thead><tr><th>Fecha</th><th>Propietario / mascota</th><th>Servicio</th><th>Veterinario</th><th>Vacuna / próxima dosis</th><th>Total</th></tr></thead><tbody>' +
      (ext.attentions.length ? ext.attentions.map(function (a) {
        return '<tr><td>' + dateLabel(a.fecha) + '</td><td>' + html(ownerName(a.propietario_id)) + '<small class="subtext">' + html(petName(a.mascota_id)) + '</small></td><td>' + html(a.servicio) + '</td><td>' + html(a.veterinario) + '</td><td>' + html(a.vacuna_nombre || a.desparasitacion || '—') + '<small class="subtext">' + (a.vacuna_proxima ? 'Próxima: ' + dateLabel(a.vacuna_proxima) : '') + '</small></td><td>' + money(a.total) + '</td></tr>';
      }).join('') : '<tr><td colspan="6">' + window.empty('✚', 'Aún no hay atenciones', 'Cada registro actualizará la historia, los saldos, el CRM y el inventario indicado.') + '</td></tr>') +
      '</tbody></table></div></section>';
    var form = $('#attentionForm');
    form.elements.propietario_id.addEventListener('change', function () {
      Array.from(form.elements.mascota_id.options).forEach(function (option) {
        if (option.value) option.hidden = option.dataset.owner !== form.elements.propietario_id.value;
      });
      form.elements.mascota_id.value = '';
    });
    form.elements.mascota_id.addEventListener('change', function () {
      var p = petBy(form.elements.mascota_id.value);
      if (p && p.weightKg) form.elements.peso_kg.value = p.weightKg;
    });
    form.addEventListener('submit', submitAttention);
  }
  async function submitAttention(event) {
    event.preventDefault();
    var form = event.currentTarget;
    var data = new FormData(form);
    var lot = form.elements.lote_id.selectedOptions[0];
    var batchId = form.elements.lote_id.value;
    var pet = petBy(form.elements.mascota_id.value);
    if (!pet) return notify('Selecciona una mascota.');
    if (data.get('vacuna_nombre') && !batchId) {
      if (!confirm('La vacuna quedará registrada sin descuento de inventario porque no elegiste un lote. ¿Continuar?')) return;
    }
    var item = batchId ? [{
      producto_id: lot.dataset.product,
      lote_id: batchId,
      cantidad: Number(data.get('cantidad_lote') || 1)
    }] : [];
    var payload = {
      propietario_id: data.get('propietario_id'), mascota_id: data.get('mascota_id'),
      cita_id: data.get('cita_id'), fecha: data.get('fecha'), veterinario: data.get('veterinario'),
      consultorio: data.get('consultorio'), servicio: data.get('servicio'), motivo: data.get('motivo'),
      hallazgos: data.get('hallazgos'), peso_kg: data.get('peso_kg'),
      vacuna_producto_id: batchId ? lot.dataset.product : '', vacuna_nombre: data.get('vacuna_nombre'),
      vacuna_dosis: data.get('vacuna_dosis'), vacuna_proxima: data.get('vacuna_proxima'),
      desparasitacion: data.get('desparasitacion'), total: data.get('total'), pagado: data.get('pagado'),
      metodo_pago: data.get('metodo_pago'), insumos: item
    };
    var button = form.querySelector('button[type=submit]');
    button.disabled = true;
    button.textContent = 'Guardando atención…';
    try {
      var result = await supa.rpc('crm_registrar_atencion_completa', { p_data: payload });
      if (result.error) fail(result.error);
      await reloadAll();
      notify('Atención guardada: historia, lote, finanzas y CRM actualizados. Puntos ganados: ' + Number((result.data || {}).puntos_ganados || 0) + '.');
    } catch (error) { notify('No se guardó la atención: ' + error.message); }
    button.disabled = false;
    button.textContent = 'Guardar atención integrada';
  }

  function renderBatchPanel() {
    if (!$('#batchRows')) return;
    ensureActionButton('#batchPanel .panel-head', 'inventory-move', '＋ Movimiento de lote');
    var warning = ext.batches.filter(function (b) { return b.vence && b.vence <= new Date(Date.now() + 30 * 86400000).toISOString().slice(0, 10); }).length;
    var low = db.products.filter(function (p) { return Number(p.stock) <= Number(p.minStock); }).length;
    var thirtyDaysAgo = new Date(Date.now() - 30 * 86400000).toISOString();
    var periodOutQty = ext.movements.filter(function (m) { return ['salida', 'uso_atencion'].includes(m.tipo) && m.created_at >= thirtyDaysAgo; }).reduce(function (sum, m) { return sum + Number(m.cantidad || 0); }, 0);
    var currentStock = db.products.reduce(function (sum, p) { return sum + Number(p.stock || 0); }, 0);
    var rotation = currentStock > 0 ? (periodOutQty / currentStock).toFixed(2) + '×' : '0×';
    $('#batchStats').innerHTML = [['Lotes', ext.batches.length], ['Vencen en 30 días', warning], ['Productos con stock bajo', low], ['Rotación de salida / 30 días', rotation]]
      .map(function (x) { return '<div class="stat"><div class="label">' + x[0] + '</div><strong>' + x[1] + '</strong></div>'; }).join('');
    $('#batchRows').innerHTML = ext.batches.map(function (b) {
      var p = productBy(b.producto_id);
      var expired = b.vence && b.vence < todayISO();
      var soon = b.vence && b.vence <= new Date(Date.now() + 30 * 86400000).toISOString().slice(0, 10);
      var tone = expired ? 'red' : soon ? 'amber' : Number(b.stock_actual) <= 0 ? 'red' : 'green';
      var state = expired ? 'Vencido' : soon ? 'Próximo a vencer' : Number(b.stock_actual) <= 0 ? 'Agotado' : 'Disponible';
      return '<tr><td>' + html(p ? p.name : 'Producto') + '</td><td>' + html(b.lote) + '</td><td>' + dateLabel(b.vence) + '</td><td>' + html(b.stock_actual) + ' ' + html(p ? p.unit : '') + '</td><td>' + money(b.costo_unitario) + '</td><td>' + statusBadge(state, tone) + '</td></tr>';
    }).join('') || '<tr><td colspan="6">' + window.empty('▦', 'Sin lotes registrados', 'Las existencias iniciales se convierten en lotes al ejecutar la ampliación SQL.') + '</td></tr>';
  }
  function openInventoryMove() {
    if (!isManager()) return notify('Solo administración y operación pueden modificar inventario.');
    var products = db.products.map(function (p) { return '<option value="' + html(p.id) + '">' + html(p.name) + ' · stock ' + html(p.stock) + '</option>'; }).join('');
    var batches = ext.batches.map(function (b) { var p = productBy(b.producto_id); return '<option value="' + html(b.id) + '" data-product="' + html(b.producto_id) + '">' + html(p ? p.name : '') + ' · ' + html(b.lote) + ' · ' + html(b.stock_actual) + '</option>'; }).join('');
    window.openFormModal('Movimiento de inventario por lote',
      '<div class="form-grid"><div class="field"><label>Movimiento *</label><select name="tipo"><option value="entrada">Entrada a lote</option><option value="salida">Salida de lote</option></select></div><div class="field"><label>Producto *</label><select name="producto_id" required>' + products + '</select></div><div class="field"><label>Lote existente para salida</label><select name="lote_id"><option value="">Selecciona para salida</option>' + batches + '</select></div><div class="field"><label>Nombre de lote para entrada *</label><input name="lote" maxlength="80"></div><div class="field"><label>Fecha de vencimiento</label><input name="vence" type="date"></div><div class="field"><label>Cantidad *</label><input name="cantidad" type="number" min="0.001" step="0.001" required></div><div class="field"><label>Costo unitario (S/)</label><input name="costo" type="number" min="0" step="0.01" value="0"></div><div class="field full"><label>Motivo *</label><input name="motivo" required></div></div>',
      async function (f) {
        var productId = f.get('producto_id');
        var type = f.get('tipo');
        var lotId = f.get('lote_id');
        if (type === 'salida' && lotId && f.elements.lote_id.selectedOptions[0].dataset.product !== productId) return notify('El lote no corresponde al producto elegido.');
        var response = await supa.rpc('crm_registrar_movimiento_lote', {
          p_producto_id: productId, p_lote_id: lotId || null, p_tipo: type, p_cantidad: Number(f.get('cantidad')),
          p_motivo: f.get('motivo'), p_lote: f.get('lote') || null, p_vence: f.get('vence') || null, p_costo: Number(f.get('costo') || 0)
        });
        if (response.error) return notify('No se guardó el movimiento: ' + response.error.message);
        window.closeModal();
        await reloadAll();
        notify('Movimiento de lote guardado y stock actualizado.');
      });
    var f = $('#modalForm');
    f.elements.tipo.addEventListener('change', function () {
      f.elements.lote.disabled = f.elements.tipo.value === 'salida';
      f.elements.vence.disabled = f.elements.tipo.value === 'salida';
      f.elements.costo.disabled = f.elements.tipo.value === 'salida';
      f.elements.lote_id.required = f.elements.tipo.value === 'salida';
    });
  }

  function appointmentValue(a, key, alt) { return a[key] || (alt ? a[alt] : '') || ''; }
  function renderEnhancedAppointments() {
    var body = $('#appointmentRows');
    if (!body) return;
    ensureActionButton('#view-citas .page-head .toolbar', 'appointment-new', '＋ Nueva cita');
    $('#appointmentCount').textContent = ext.appointments.length + ' citas';
    body.innerHTML = ext.appointments.map(function (a) {
      var pet = appointmentValue(a, 'pet_name', 'petName') || petName(a.pet_id || a.petId);
      var owner = appointmentValue(a, 'owner_name', 'ownerName') || ownerName(a.client_id || a.clientId);
      var status = a.status || 'Pendiente';
      var isConfirmed = status === 'Confirmada';
      var time = (a.start_time || a.time || '').toString().slice(0, 5);
      var end = (a.end_time || '').toString().slice(0, 5);
      return '<tr><td><b>' + html(a.code || '—') + '</b><small class="subtext">' + statusBadge(status, isConfirmed ? 'green' : status === 'Cancelada' ? 'red' : 'amber') + (a.no_show ? ' · Inasistencia' : '') + '</small></td>' +
        '<td>' + dateLabel(a.date) + '<small class="subtext">' + html(time) + (end ? '–' + html(end) : '') + '</small></td>' +
        '<td>' + html(a.service || a.specialty || '') + '<small class="subtext">' + html(a.veterinarian || 'Sin asignar') + ' · ' + html(a.consultorio || 'Sin consultorio') + '</small></td>' +
        '<td>' + html(pet) + '<small class="subtext">' + html(a.species || '') + ' · ' + html(a.breed || '') + '</small></td>' +
        '<td>' + html(owner) + '<small class="subtext">' + html(a.phone || '') + '</small></td><td>' + html(a.reason || '') + '</td>' +
        '<td class="actions">' + (status === 'Pendiente de confirmación' || status === 'Pendiente' ? '<button class="text-btn" data-extra-action="appointment-schedule" data-id="' + html(a.id) + '">Agendar</button>' : '') +
        (isConfirmed ? '<button class="text-btn" data-extra-action="appointment-reschedule" data-id="' + html(a.id) + '">Reprogramar</button><button class="text-btn" data-extra-action="appointment-reminder" data-id="' + html(a.id) + '">Simular aviso</button><button class="text-btn" data-extra-action="appointment-noshow" data-id="' + html(a.id) + '">Inasistencia</button><button class="text-btn danger" data-extra-action="appointment-cancel" data-id="' + html(a.id) + '">Cancelar</button>' : '') +
        (status === 'Cancelada' ? statusBadge('Aviso ' + (a.reminder_status || 'Pendiente'), '') : '') + '</td></tr>';
    }).join('') || '<tr><td colspan="7">' + window.empty('▧', 'Todavía no hay solicitudes', 'Las citas públicas y las citas internas aparecerán aquí.') + '</td></tr>';
  }
  function openScheduleForm(existing) {
    if (!isManager()) return notify('Solo administración y operación pueden agendar o reprogramar.');
    var a = existing || {};
    var clients = db.clients.map(function (c) { return '<option value="' + html(c.id) + '"' + (a.client_id === c.id || a.clientId === c.id ? ' selected' : '') + '>' + html(c.name) + '</option>'; }).join('');
    var pets = db.clients.reduce(function (all, c) { return all.concat((c.pets || []).map(function (p) { return '<option value="' + html(p.id) + '" data-owner="' + html(c.id) + '"' + ((a.pet_id === p.id || a.petId === p.id) ? ' selected' : '') + '>' + html(p.name) + ' · ' + html(c.name) + '</option>'; })); }, []).join('');
    var content = '<div class="form-grid"><div class="field"><label>Propietario</label><select name="clientId"><option value="">Solicitud pública / sin ficha</option>' + clients + '</select></div>' +
      '<div class="field"><label>Mascota</label><select name="petId"><option value="">Sin vincular</option>' + pets + '</select></div>' +
      '<div class="field"><label>Nombre del propietario *</label><input name="ownerName" required value="' + html(a.owner_name || a.ownerName || '') + '"></div>' +
      '<div class="field"><label>Celular *</label><input name="phone" required pattern="9[0-9]{8}" maxlength="9" value="' + html(String(a.phone || '').replace(/\\D/g, '').replace(/^51/, '')) + '"></div>' +
      '<div class="field"><label>Fecha *</label><input name="date" type="date" required value="' + html(a.date || todayISO()) + '"></div>' +
      '<div class="field"><label>Servicio *</label><input name="service" required value="' + html(a.service || a.specialty || '') + '"></div>' +
      '<div class="field"><label>Veterinario *</label><input name="veterinarian" required value="' + html(a.veterinarian || '') + '"></div>' +
      '<div class="field"><label>Consultorio *</label><input name="consultorio" required value="' + html(a.consultorio || '') + '"></div>' +
      '<div class="field"><label>Inicio *</label><input name="start_time" type="time" required value="' + html(a.start_time || a.time || '09:00') + '"></div>' +
      '<div class="field"><label>Fin *</label><input name="end_time" type="time" required value="' + html(a.end_time || '09:30') + '"></div>' +
      '<div class="field full"><label>Motivo</label><textarea name="reason">' + html(a.reason || '') + '</textarea></div></div>';
    window.openFormModal(existing ? 'Agendar o reprogramar cita' : 'Nueva cita', content, async function (f) {
      var start = f.get('start_time');
      var end = f.get('end_time');
      if (end <= start) return notify('La hora de fin debe ser posterior al inicio.');
      var client = db.clients.find(function (c) { return c.id === f.get('clientId'); });
      var pet = petBy(f.get('petId'));
      var payload = {
        client_id: client ? client.id : null, pet_id: pet ? pet.id : null,
        owner_name: f.get('ownerName').trim(), phone: f.get('phone').trim(),
        pet_name: pet ? pet.name : (a.pet_name || a.petName || ''), species: pet ? pet.species : (a.species || null),
        breed: pet ? pet.breed : (a.breed || null), sex: pet ? pet.sex : (a.sex || null),
        reason: f.get('reason'), specialty: f.get('service'), service: f.get('service'),
        veterinarian: f.get('veterinarian').trim(), consultorio: f.get('consultorio').trim(),
        date: f.get('date'), time: start, start_time: start, end_time: end,
        status: 'Confirmada', reminder_status: 'Pendiente', no_show: false, updated_at: new Date().toISOString()
      };
      var res;
      if (existing) res = await supa.from('crm_appointments').update(payload).eq('id', a.id);
      else {
        payload.id = id();
        payload.code = 'AND-' + todayISO().replace(/-/g, '').slice(2) + '-' + payload.id.slice(0, 6).toUpperCase();
        res = await supa.from('crm_appointments').insert(payload);
      }
      if (res.error) {
        var msg = res.error.code === '23P01' ? 'Ese horario se cruza con otra cita del veterinario o consultorio.' : res.error.message;
        return notify('No se pudo guardar la cita: ' + msg);
      }
      if (client) {
        var oppRes = await supa.from('crm_records').select('record_id,payload').eq('collection', 'opportunities').eq('payload->>clientId', client.id).not('payload->>status', 'in', '(Ganado,Perdido)').limit(1);
        if (!oppRes.error) {
          var opportunity = (oppRes.data || [])[0];
          if (opportunity) {
            var nextPayload = Object.assign({}, opportunity.payload, { status: 'Cita', clientName: client.name, updatedAt: new Date().toISOString() });
            var stageRes = await supa.from('crm_records').update({ payload: nextPayload, updated_at: new Date().toISOString() }).eq('collection', 'opportunities').eq('record_id', opportunity.record_id);
            if (stageRes.error) notify('La cita se guardó, pero no se actualizó la etapa del CRM: ' + stageRes.error.message);
          } else if (!existing) {
            var newOpportunityId = id();
            var stageRes = await supa.from('crm_records').insert({ collection: 'opportunities', record_id: newOpportunityId, payload: { id: newOpportunityId, clientId: client.id, clientName: client.name, title: f.get('service'), amount: 0, status: 'Cita', note: 'Cita agendada ' + f.get('date') }, updated_at: new Date().toISOString() });
            if (stageRes.error) notify('La cita se guardó, pero no se creó la etapa del CRM: ' + stageRes.error.message);
          }
        }
      }
      window.closeModal();
      await reloadAll();
      notify(existing ? 'Cita confirmada o reprogramada.' : 'Cita agendada.');
    });
    var form = $('#modalForm');
    form.elements.clientId.addEventListener('change', function () {
      Array.from(form.elements.petId.options).forEach(function (o) { if (o.value) o.hidden = o.dataset.owner !== form.elements.clientId.value; });
    });
  }
  async function updateAppointment(idValue, fields, message) {
    if (!isManager()) return notify('No tienes permiso para cambiar esta cita.');
    var res = await supa.from('crm_appointments').update(Object.assign({ updated_at: new Date().toISOString() }, fields)).eq('id', idValue);
    if (res.error) return notify('No se actualizó la cita: ' + res.error.message);
    await reloadAll();
    notify(message);
  }

  function renderClaimCases() {
    var body = $('#claimCaseRows');
    if (!body) return;
    ensureActionButton('#claimCasePanel .panel-head', 'claim-new', '＋ Registrar caso');
    body.innerHTML = ext.claims.map(function (c) {
      return '<tr><td><b>' + html(c.codigo) + '</b><small class="subtext">' + html(c.tipo) + '</small></td>' +
        '<td>' + html(ownerName(c.propietario_id)) + '<small class="subtext">' + html(petName(c.mascota_id)) + '</small></td>' +
        '<td>' + dateLabel(c.fecha_recepcion) + '<small class="subtext">Límite: ' + dateLabel(c.fecha_limite) + ' ' + dueLabel(c.fecha_limite) + '</small></td>' +
        '<td>' + html(c.responsable) + '</td><td>' + statusBadge(c.estado, c.estado === 'Cerrado' ? 'green' : c.fecha_limite < todayISO() ? 'red' : 'amber') + '</td>' +
        '<td>' + html(c.respuesta || 'Sin respuesta') + '<small class="subtext">Causa: ' + html(c.causa || 'Pendiente') + '</small></td>' +
        '<td>' + byRoleButton('Editar', 'claim-edit-' + c.id) + '</td></tr>';
    }).join('') || '<tr><td colspan="7">' + window.empty('✓', 'Sin reclamos o quejas', 'Registra el tipo, responsable, vínculo con atención y plazo máximo de 15 días hábiles.') + '</td></tr>';
  }
  function openClaimForm(existing) {
    if (!isManager()) return notify('Solo administración y operación pueden registrar reclamos.');
    var c = existing || {};
    var pets = db.clients.reduce(function (all, client) {
      return all.concat((client.pets || []).map(function (p) { return '<option value="' + html(p.id) + '" data-owner="' + html(client.id) + '"' + (c.mascota_id === p.id ? ' selected' : '') + '>' + html(p.name) + ' · ' + html(client.name) + '</option>'; }));
    }, []).join('');
    var attentionOptions = ext.attentions.map(function (a) { return '<option value="' + html(a.id) + '"' + (c.atencion_id === a.id ? ' selected' : '') + '>' + dateLabel(a.fecha) + ' · ' + html(a.servicio) + ' · ' + html(petName(a.mascota_id)) + '</option>'; }).join('');
    var formHtml = '<div class="form-grid"><div class="field"><label>Tipo *</label><select name="tipo"><option' + (c.tipo === 'Queja' ? ' selected' : '') + '>Reclamo</option><option' + (c.tipo === 'Queja' ? ' selected' : '') + '>Queja</option></select></div>' +
      '<div class="field"><label>Responsable *</label><input name="responsable" required value="' + html(c.responsable || '') + '"></div>' +
      '<div class="field"><label>Mascota</label><select name="mascota_id"><option value="">Sin vincular</option>' + pets + '</select></div>' +
      '<div class="field"><label>Atención relacionada</label><select name="atencion_id"><option value="">Sin vincular</option>' + attentionOptions + '</select></div>' +
      '<div class="field"><label>Fecha de recepción</label><input name="fecha_recepcion" type="date" value="' + html(c.fecha_recepcion || todayISO()) + '"></div>' +
      '<div class="field"><label>Plazo en días hábiles (máximo 15)</label><select name="dias_habiles">' + Array.from({ length: 15 }, function (_, i) { var n = i + 1; return '<option value="' + n + '"' + (Number(c.dias_habiles || 15) === n ? ' selected' : '') + '>' + n + '</option>'; }).join('') + '</select></div>' +
      '<div class="field"><label>Estado</label><select name="estado"><option>Abierto</option><option>En atención</option><option>Respondido</option><option>Cerrado</option></select></div>' +
      '<div class="field full"><label>Detalle del caso *</label><textarea name="detalle" required>' + html(c.detalle || '') + '</textarea></div>' +
      '<div class="field full"><label>Respuesta</label><textarea name="respuesta">' + html(c.respuesta || '') + '</textarea></div>' +
      '<div class="field full"><label>Causa identificada</label><textarea name="causa">' + html(c.causa || '') + '</textarea></div></div>';
    window.openFormModal(existing ? 'Actualizar caso' : 'Registrar reclamo o queja', formHtml, async function (f) {
      var pet = petBy(f.get('mascota_id'));
      var date = f.get('fecha_recepcion') || todayISO();
      var days = Math.min(15, Math.max(1, Number(f.get('dias_habiles')) || 15));
      var row = {
        tipo: f.get('tipo'), propietario_id: pet ? pet.clientId : c.propietario_id || null,
        mascota_id: pet ? pet.id : null, atencion_id: f.get('atencion_id') || null,
        responsable: f.get('responsable').trim(), estado: f.get('estado') || 'Abierto',
        fecha_recepcion: date, dias_habiles: days, fecha_limite: nextBusinessDate(date, days),
        detalle: f.get('detalle').trim(), respuesta: f.get('respuesta') || null, causa: f.get('causa') || null,
        updated_at: new Date().toISOString()
      };
      var res;
      if (existing) res = await supa.from('crm_reclamos').update(row).eq('id', c.id);
      else {
        row.id = id();
        row.codigo = 'REC-' + date.replace(/-/g, '') + '-' + row.id.slice(0, 5).toUpperCase();
        res = await supa.from('crm_reclamos').insert(row);
      }
      if (res.error) return notify('No se guardó el caso: ' + res.error.message);
      window.closeModal();
      await loadExtraData();
      notify('Caso guardado con fecha límite calculada en días hábiles.');
    });
  }

  function proposalText(segment, objective, offer, channel) {
    var greeting = segment === 'En riesgo' ? 'Queremos acompañarte de nuevo' : segment === 'Frecuentes' ? 'Gracias por confiar en ANDARA' : 'Conoce el seguimiento de ANDARA';
    var ch = channel === 'WhatsApp' ? 'Escríbenos por este medio' : channel === 'Llamada' ? 'Puedes solicitar que te contactemos' : 'Responde a este correo';
    return greeting + '. ' + offer + '. Objetivo: ' + objective + '. ' + ch + '. Si prefieres no recibir promociones, puedes revocar tu consentimiento cuando quieras.';
  }
  function renderCampaigns() {
    var body = $('#campaignRows');
    var composer = $('#campaignComposer');
    if (!body || !composer) return;
    body.innerHTML = ext.campaigns.map(function (c) {
      var result = c.es_simulacion ? 'Simulado: ' + (c.alcance_simulado || 0) + ' contactos · ' + (c.respuestas_simuladas || 0) + ' respuestas · ' + (c.conversiones_simuladas || 0) + ' conversiones · ROI ' + Number(c.retorno_simulado || 0) + '%' : 'Sin resultados';
      var actions = '';
      if (c.estado === 'Borrador' && isManager()) actions += '<button class="text-btn" data-extra-action="campaign-approve" data-id="' + html(c.id) + '">Aprobar</button>';
      if (c.estado === 'Aprobada' && isManager()) actions += '<button class="text-btn" data-extra-action="campaign-simulate" data-id="' + html(c.id) + '">Simular</button>';
      return '<tr><td><b>' + html(c.nombre) + '</b><small class="subtext">' + html(c.objetivo) + '</small></td><td>' + html(c.segmento) + '<small class="subtext">' + html(c.canal) + '</small></td><td>' + dateLabel(c.fecha_inicio) + '–' + dateLabel(c.fecha_fin) + '</td><td>' + statusBadge(c.estado, c.estado === 'Simulada' ? 'green' : 'amber') + '</td><td>' + html(result) + (c.es_simulacion ? '<small class="subtext">Resultados simulados; no se enviaron mensajes.</small>' : '') + '</td><td>' + actions + '</td></tr>';
    }).join('') || '<tr><td colspan="6">' + window.empty('✳', 'Sin propuestas', 'Crea una propuesta por segmento y solicita aprobación humana antes de simular resultados.') + '</td></tr>';
    composer.innerHTML = '<div class="panel"><div class="panel-head"><h2>Propuesta por segmento</h2><span class="badge">No envía mensajes</span></div>' +
      '<form id="campaignForm"><div class="form-grid">' +
      '<div class="field"><label>Nombre de campaña *</label><input name="nombre" required></div>' +
      '<div class="field"><label>Segmento *</label><select name="segmento"><option>Todos</option><option>Frecuentes</option><option>En riesgo</option><option>Nuevos</option><option>Vacuna próxima</option></select></div>' +
      '<div class="field"><label>Objetivo *</label><input name="objetivo" required placeholder="Retención, recurrencia…"></div>' +
      '<div class="field"><label>Canal *</label><select name="canal"><option>WhatsApp</option><option>Correo electrónico</option><option>Llamada</option></select></div>' +
      '<div class="field"><label>Oferta *</label><input name="oferta" required></div>' +
      '<div class="field"><label>Valor esperado por conversión (S/)</label><input name="valor_conversion" type="number" min="0" step="0.01" value="0"></div>' +
      '<div class="field"><label>Inicio *</label><input name="fecha_inicio" type="date" value="' + todayISO() + '" required></div>' +
      '<div class="field"><label>Fin *</label><input name="fecha_fin" type="date" value="' + todayISO() + '" required></div>' +
      '<div class="field"><label>Presupuesto (S/)</label><input name="presupuesto" type="number" min="0" step="0.01" value="0"></div>' +
      '<div class="field"><label>KPI objetivo *</label><input name="kpi_objetivo" required placeholder="Ej. conversión 8%"></div>' +
      '<div class="field full"><label>Público *</label><input name="publico" required placeholder="Describe al público objetivo"></div>' +
      '<div class="field full"><label>Mensaje</label><textarea name="mensaje" required></textarea></div>' +
      '</div><div class="quick"><button class="btn" type="button" data-extra-action="campaign-draft">Generar borrador de mensaje</button><button class="btn primary" type="submit">Guardar como borrador</button><span class="muted" id="campaignEligible"></span></div></form></div>';
    var form = $('#campaignForm');
    form.elements.canal.addEventListener('change', updateEligible);
    form.elements.segmento.addEventListener('change', updateEligible);
    form.elements.oferta.addEventListener('input', updateEligible);
    updateEligible();
    form.addEventListener('submit', saveCampaign);
  }
  function updateEligible() {
    var form = $('#campaignForm');
    if (!form) return;
    var contacts = selectedSegment(form.elements.segmento.value).filter(function (c) { return consented(c, form.elements.canal.value); });
    var el = $('#campaignEligible');
    if (el) el.textContent = 'Contactos con consentimiento vigente para este canal: ' + contacts.length;
  }
  async function saveCampaign(event) {
    event.preventDefault();
    if (!isManager()) return notify('Solo administración y operación pueden crear campañas.');
    var f = event.currentTarget;
    var data = new FormData(f);
    var row = {
      nombre: data.get('nombre').trim(), segmento: data.get('segmento'), objetivo: data.get('objetivo').trim(),
      publico: data.get('publico').trim(), oferta: data.get('oferta').trim(), mensaje: data.get('mensaje').trim(),
      canal: data.get('canal'), fecha_inicio: data.get('fecha_inicio'), fecha_fin: data.get('fecha_fin'),
      presupuesto: Number(data.get('presupuesto') || 0), valor_conversion: Number(data.get('valor_conversion') || 0),
      kpi_objetivo: data.get('kpi_objetivo').trim(), estado: 'Borrador', es_simulacion: true
    };
    var result = await supa.from('crm_campanas').insert(row);
    if (result.error) return notify('No se guardó la campaña: ' + result.error.message);
    f.reset();
    await loadExtraData();
    notify('Propuesta guardada como borrador. Falta aprobación humana.');
  }
  async function approveCampaign(idValue) {
    if (!isManager()) return notify('La aprobación está limitada a administración u operación.');
    if (!confirm('Confirma que una persona responsable revisó y aprueba esta propuesta. No se enviará ningún mensaje.')) return;
    var result = await supa.rpc('crm_aprobar_campana', { p_id: idValue });
    if (result.error) return notify('No se aprobó la propuesta: ' + result.error.message);
    await loadExtraData();
    notify('Aprobación humana registrada. Puedes simular resultados sin enviar mensajes.');
  }
  async function simulateCampaign(idValue) {
    if (!isManager()) return notify('Solo una persona responsable puede ejecutar la simulación.');
    var campaign = ext.campaigns.find(function (c) { return c.id === idValue; });
    if (!campaign || campaign.estado !== 'Aprobada') return notify('La campaña requiere aprobación humana.');
    var contacts = selectedSegment(campaign.segmento).filter(function (c) { return consented(c, campaign.canal); }).map(function (c) { return c.id; });
    var result = await supa.rpc('crm_simular_campana', { p_id: idValue, p_contactos: contacts });
    if (result.error) return notify('No se simuló la campaña: ' + result.error.message);
    await loadExtraData();
    notify('Simulación guardada. Alcance con consentimiento: ' + Number(result.data.alcance || 0) + '. No se enviaron mensajes.');
  }

  function renderSupplierScores() {
    var host = $('#supplierScoreRows');
    if (!host) return;
    host.innerHTML = '<div class="table-card"><table><thead><tr><th>Proveedor</th><th>Condiciones</th><th>Plazo</th><th>Compras</th><th>Cumplimiento medido</th><th>Evaluación</th></tr></thead><tbody>' +
      (db.providers.map(function (p) {
        var buys = db.purchases.filter(function (x) { return x.providerId === p.id; });
        var measured = buys.filter(function (x) { return x.receivedDate && x.expectedDate; });
        var onTime = measured.filter(function (x) { return x.receivedDate <= x.expectedDate; }).length;
        var rate = measured.length ? Math.round(onTime * 100 / measured.length) + '%' : 'Pendiente de fechas';
        var score = p.rating ? Number(p.rating) + '/5' : 'Sin calificación';
        return '<tr><td>' + html(p.name) + '</td><td>' + html(p.conditions || '—') + '</td><td>' + html(p.deliveryDays || 0) + ' días</td><td>' + buys.length + '</td><td>' + rate + '</td><td>' + score + '</td></tr>';
      }).join('') || '<tr><td colspan="6">Registra proveedores para medir plazos y condiciones.</td></tr>') + '</tbody></table></div>';
  }
  function openEnhancedPurchase() {
    if (!isManager()) return notify('Solo administración y operación pueden registrar compras.');
    if (!db.providers.length || !db.products.length) return notify('Registra primero un proveedor y un producto.');
    var providers = db.providers.map(function (p) { return '<option value="' + html(p.id) + '">' + html(p.name) + '</option>'; }).join('');
    var products = db.products.map(function (p) { return '<option value="' + html(p.id) + '" data-provider="' + html(p.providerId) + '" data-cost="' + Number(p.cost || 0) + '">' + html(p.name) + '</option>'; }).join('');
    window.openFormModal('Compra y recepción de proveedor',
      '<div class="form-grid"><div class="field"><label>Proveedor *</label><select name="providerId" required>' + providers + '</select></div><div class="field"><label>Producto *</label><select name="productId" required>' + products + '</select></div>' +
      '<div class="field"><label>Fecha de pedido *</label><input type="date" name="date" value="' + todayISO() + '" required></div><div class="field"><label>Fecha esperada</label><input type="date" name="expectedDate"></div>' +
      '<div class="field"><label>Fecha recibida</label><input type="date" name="receivedDate" value="' + todayISO() + '"></div><div class="field"><label>Lote *</label><input name="lot" required></div>' +
      '<div class="field"><label>Vencimiento del lote</label><input type="date" name="expiry"></div><div class="field"><label>Cantidad *</label><input type="number" name="quantity" min="0.001" step="0.001" required></div>' +
      '<div class="field"><label>Costo unitario *</label><input type="number" name="unitCost" min="0" step="0.01" required></div><div class="field"><label>Estado de pago</label><select name="paymentStatus"><option>Pagado</option><option>Pendiente</option><option>Parcial</option></select></div></div>',
      async function (f) {
        var product = productBy(f.get('productId'));
        if (!product || product.providerId !== f.get('providerId')) return notify('El producto no corresponde al proveedor seleccionado.');
        var qty = Number(f.get('quantity'));
        var cost = Number(f.get('unitCost'));
        var receive = await supa.rpc('crm_registrar_movimiento_lote', {
          p_producto_id: product.id, p_lote_id: null, p_tipo: 'entrada', p_cantidad: qty,
          p_motivo: 'Recepción de compra a proveedor', p_lote: f.get('lot'), p_vence: f.get('expiry') || null, p_costo: cost
        });
        if (receive.error) return notify('No se recibió el lote: ' + receive.error.message);
        db.purchases.push({
          id: id(), providerId: product.providerId, productId: product.id, productName: product.name,
          date: f.get('date'), expectedDate: f.get('expectedDate'), receivedDate: f.get('receivedDate'),
          quantity: qty, unitCost: cost, total: qty * cost, paymentStatus: f.get('paymentStatus'), lot: f.get('lot')
        });
        if (f.get('paymentStatus') === 'Pagado') {
          db.expenses.push({ id: id(), description: 'Compra a proveedor · ' + product.name + ' · lote ' + f.get('lot'), category: 'Insumos', amount: qty * cost, date: f.get('receivedDate') || f.get('date'), responsible: '' });
        }
        var saved = await baseSave();
        if (!saved) return;
        window.closeModal();
        await reloadAll();
        notify('Compra registrada, lote recibido y existencia actualizada.');
      });
  }

  function renderObligations() {
    var body = $('#obligationRows');
    if (!body) return;
    ensureActionButton('#financeObligations .panel-head', 'finance-new', '＋ Registrar compromiso');
    var pending = ext.obligations.filter(function (x) { return Number(x.pagado || 0) < Number(x.monto || 0); });
    var overdue = pending.filter(function (x) { return x.fecha_vencimiento && x.fecha_vencimiento < todayISO(); });
    var paid = ext.obligations.reduce(function (n, x) { return n + Number(x.pagado || 0); }, 0);
    $('#obligationStats').innerHTML = [['Compromisos', ext.obligations.length], ['Pendientes', pending.length], ['Vencidos', overdue.length], ['Pagos aplicados', money(paid)]]
      .map(function (x) { return '<div class="stat"><div class="label">' + x[0] + '</div><strong style="font-size:20px">' + x[1] + '</strong></div>'; }).join('');
    body.innerHTML = ext.obligations.map(function (o) {
      var tone = o.estado === 'Pagado' ? 'green' : o.fecha_vencimiento && o.fecha_vencimiento < todayISO() ? 'red' : 'amber';
      return '<tr><td>' + html(o.tipo) + '<small class="subtext">' + html(o.concepto) + '</small></td><td>' + html(o.tercero || '—') + '</td><td>' + money(o.monto) + '<small class="subtext">Pagado: ' + money(o.pagado) + '</small></td><td>' + dateLabel(o.fecha_vencimiento) + ' ' + dueLabel(o.fecha_vencimiento) + '</td><td>' + statusBadge(o.estado, tone) + '</td><td>' + (Number(o.pagado) < Number(o.monto) && isManager() ? '<button class="text-btn" data-extra-action="finance-pay" data-id="' + html(o.id) + '">Registrar pago</button>' : '') + '</td></tr>';
    }).join('') || '<tr><td colspan="6">' + window.empty('S/', 'Sin compromisos', 'Puedes registrar sueldos y cuentas por pagar o cobrar.') + '</td></tr>';
  }
  function openObligation() {
    if (!isManager()) return notify('Solo administración y operación pueden registrar compromisos.');
    window.openFormModal('Nuevo compromiso financiero',
      '<div class="form-grid"><div class="field"><label>Tipo *</label><select name="tipo"><option>Sueldo</option><option>Por pagar</option><option>Por cobrar</option></select></div><div class="field"><label>Concepto *</label><input name="concepto" required></div><div class="field"><label>Tercero</label><input name="tercero" placeholder="Personal, proveedor o cliente"></div><div class="field"><label>Monto (S/) *</label><input name="monto" type="number" min="0.01" step="0.01" required></div><div class="field"><label>Pagado / cobrado</label><input name="pagado" type="number" min="0" step="0.01" value="0"></div><div class="field"><label>Fecha de emisión</label><input name="fecha_emision" type="date" value="' + todayISO() + '"></div><div class="field"><label>Vencimiento</label><input name="fecha_vencimiento" type="date"></div><div class="field"><label>Línea</label><input name="linea" placeholder="Consulta, farmacia, tienda…"></div><div class="field full"><label>Notas</label><textarea name="notas"></textarea></div></div>',
      async function (f) {
        var monto = Number(f.get('monto'));
        var paid = Number(f.get('pagado') || 0);
        if (paid > monto) return notify('El pago no puede superar el monto.');
        var row = {
          tipo: f.get('tipo'), concepto: f.get('concepto').trim(), tercero: f.get('tercero') || null,
          monto: monto, pagado: paid, fecha_emision: f.get('fecha_emision') || todayISO(),
          fecha_vencimiento: f.get('fecha_vencimiento') || null,
          estado: paid >= monto ? 'Pagado' : paid > 0 ? 'Parcial' : 'Pendiente',
          linea: f.get('linea') || null, notas: f.get('notas') || null
        };
        var res = await supa.from('crm_compromisos_financieros').insert(row);
        if (res.error) return notify('No se guardó: ' + res.error.message);
        window.closeModal();
        await loadExtraData();
        notify('Compromiso financiero registrado.');
      });
  }
  async function payObligation(idValue) {
    var row = ext.obligations.find(function (x) { return x.id === idValue; });
    if (!row || !isManager()) return;
    window.openFormModal('Registrar pago o cobro',
      '<div class="field"><label>Monto aplicado (S/) *</label><input name="amount" type="number" min="0.01" max="' + (Number(row.monto) - Number(row.pagado)) + '" step="0.01" required></div><p class="muted">Saldo: ' + money(Number(row.monto) - Number(row.pagado)) + '</p>',
      async function (f) {
        var amount = Number(f.get('amount'));
        if (amount > Number(row.monto) - Number(row.pagado)) return notify('El monto excede el saldo.');
        var res = await supa.rpc('crm_aplicar_compromiso', { p_id: idValue, p_monto: amount });
        if (res.error) return notify('No se guardó el pago: ' + res.error.message);
        window.closeModal();
        await loadExtraData();
        notify('Pago o cobro aplicado.');
      });
  }

  function dashboardMetrics(moduleKey, from, to) {
    var sales = db.sales.filter(function (s) { return (!from || s.date >= from) && (!to || s.date <= to); });
    var services = ext.attentions.filter(function (a) { var d = String(a.fecha).slice(0, 10); return (!from || d >= from) && (!to || d <= to); });
    var appointments = ext.appointments.filter(function (a) { return (!from || a.date >= from) && (!to || a.date <= to); });
    var claims = ext.claims.filter(function (c) { return (!from || c.fecha_recepcion >= from) && (!to || c.fecha_recepcion <= to); });
    var obligations = ext.obligations.filter(function (o) { return (!from || (o.fecha_vencimiento || '') >= from) && (!to || (o.fecha_vencimiento || '') <= to); });
    var campaigns = ext.campaigns.filter(function (c) { return (!from || c.fecha_inicio >= from) && (!to || c.fecha_inicio <= to); });
    var petshopOrders = ext.orders.filter(function (o) { var d=String(o.created_at||'').slice(0,10); return (!from || d>=from) && (!to || d<=to); });
    // Cada atención ya crea su movimiento en transacciones; no sumarla dos veces.
    var income = sales.reduce(function (sum, s) { return sum + Number(s.paid || 0); }, 0);
    var expenses = db.expenses.filter(function (x) { return (!from || x.date >= from) && (!to || x.date <= to); }).reduce(function (n, x) { return n + Number(x.amount || 0); }, 0);
    var frequencies = db.clients.map(function (c) { return rfm(c).frequency; });
    var lastYear = Date.now() - 365 * 86400000;
    var active = db.clients.filter(function (c) { return (c.pets || []).some(function (p) { return (p.services || []).some(function (s) { return s.date && new Date(s.date + 'T12:00:00').getTime() >= lastYear; }); }); }).length;
    var abandoned = db.clients.filter(function (c) { return rfm(c).recency > 90; }).length;
    var avgTicket = sales.length ? sales.reduce(function (n, s) { return n + Number(s.total || 0); }, 0) / sales.length : 0;
    var clv = db.clients.length ? db.sales.reduce(function (n, s) { return n + Number(s.total || 0); }, 0) / db.clients.length : 0;
    var options = {
      general: [['Ingresos cobrados', money(income)], ['Atenciones', services.length], ['Citas', appointments.length], ['Reclamos abiertos', claims.filter(function (c) { return c.estado !== 'Cerrado'; }).length], ['Retención estimada', db.clients.length ? Math.round(active * 100 / db.clients.length) + '%' : '0%'], ['Margen de caja', money(income - expenses)], ['Pedidos PET SHOP',petshopOrders.length], ['Ventas PET SHOP verificadas',money(petshopOrders.filter(function(o){return ['Pago verificado','En preparación','Enviado','Entregado'].indexOf(o.estado)>=0;}).reduce(function(n,o){return n+Number(o.total||0);},0))]],
      clientes: [['Propietarios', db.clients.length], ['Retención 12 meses', db.clients.length ? Math.round(active * 100 / db.clients.length) + '%' : '0%'], ['En riesgo / abandono', abandoned], ['Frecuencia media', frequencies.length ? (frequencies.reduce(function (a, b) { return a + b; }, 0) / frequencies.length).toFixed(1) : '0'], ['Ticket promedio', money(avgTicket)], ['CLV histórico por cliente', money(clv)]],
      atencion: [['Atenciones', services.length], ['Vacunas', services.filter(function (a) { return !!a.vacuna_nombre; }).length], ['Próximas dosis', services.filter(function (a) { return a.vacuna_proxima && a.vacuna_proxima >= todayISO(); }).length], ['Veterinarios activos', new Set(services.map(function (a) { return a.veterinario; })).size]],
      crm: [['Oportunidades', db.opportunities.length], ['Seguimientos pendientes', db.reminders.filter(function (r) { return r.status !== 'Completado'; }).length], ['Recurrentes', db.clients.filter(function (c) { return rfm(c).frequency >= 3; }).length], ['En riesgo', abandoned], ['Puntos disponibles', ext.loyalty.reduce(function (n, x) { return n + Number(x.puntos || 0); }, 0)]],
      citas: [['Citas', appointments.length], ['Confirmadas', appointments.filter(function (a) { return a.status === 'Confirmada'; }).length], ['Inasistencias', appointments.filter(function (a) { return a.no_show; }).length], ['Canceladas', appointments.filter(function (a) { return a.status === 'Cancelada'; }).length]],
      inventario: [['Productos', db.products.length], ['Stock bajo', db.products.filter(function (p) { return Number(p.stock) <= Number(p.minStock); }).length], ['Lotes en periodo', ext.batches.filter(function (b) { var d = String(b.created_at || '').slice(0, 10); return (!from || d >= from) && (!to || d <= to); }).length], ['Vencen en el periodo', ext.batches.filter(function (b) { return b.vence && (!from || b.vence >= from) && (!to || b.vence <= to); }).length]],
      proveedores: [['Proveedores', db.providers.length], ['Compras en periodo', db.purchases.filter(function (x) { return (!from || x.date >= from) && (!to || x.date <= to); }).length], ['Compras registradas', money(db.purchases.filter(function (x) { return (!from || x.date >= from) && (!to || x.date <= to); }).reduce(function (n, x) { return n + Number(x.total || 0); }, 0))], ['Con plazo definido', db.providers.filter(function (p) { return Number(p.deliveryDays) > 0; }).length]],
      finanzas: [['Ingresos cobrados', money(income)], ['Egresos registrados', money(expenses)], ['Flujo neto', money(income - expenses)], ['Ticket promedio', money(avgTicket)], ['Cuentas por pagar', money(obligations.filter(function (o) { return o.tipo === 'Por pagar' || o.tipo === 'Sueldo'; }).reduce(function (n, o) { return n + Number(o.monto) - Number(o.pagado); }, 0))], ['Cuentas por cobrar', money(obligations.filter(function (o) { return o.tipo === 'Por cobrar'; }).reduce(function (n, o) { return n + Number(o.monto) - Number(o.pagado); }, 0))]],
      reclamos: [['Casos', claims.length], ['Abiertos', claims.filter(function (c) { return c.estado === 'Abierto'; }).length], ['Vencidos', claims.filter(function (c) { return c.fecha_limite < todayISO() && c.estado !== 'Cerrado'; }).length], ['Cerrados', claims.filter(function (c) { return c.estado === 'Cerrado'; }).length]],
      marketing: [['Campañas', campaigns.length], ['Borradores', campaigns.filter(function (c) { return c.estado === 'Borrador'; }).length], ['Aprobadas', campaigns.filter(function (c) { return c.estado === 'Aprobada'; }).length], ['Alcance simulado', campaigns.reduce(function (n, c) { return n + Number(c.alcance_simulado || 0); }, 0)]],
      petshop: [['Pedidos',petshopOrders.length],['Pendiente de verificación',petshopOrders.filter(function(o){return o.estado==='Pendiente de verificación de pago';}).length],['En preparación',petshopOrders.filter(function(o){return o.estado==='En preparación';}).length],['Enviados',petshopOrders.filter(function(o){return o.estado==='Enviado';}).length],['Entregados',petshopOrders.filter(function(o){return o.estado==='Entregado';}).length],['Ventas verificadas',money(petshopOrders.filter(function(o){return ['Pago verificado','En preparación','Enviado','Entregado'].indexOf(o.estado)>=0;}).reduce(function(n,o){return n+Number(o.total||0);},0))]]
    };
    return options[moduleKey] || options.general;
  }
  function renderDashboard() {
    var section = $('#view-tableros');
    if (!section) return;
    var module = $('#dashboardModule') ? $('#dashboardModule').value : 'general';
    var from = $('#dashboardFrom') ? $('#dashboardFrom').value : '';
    var to = $('#dashboardTo') ? $('#dashboardTo').value : '';
    var modules = [['general', 'Gerencia'], ['clientes', 'Clientes'], ['atencion', 'Atención'], ['crm', 'CRM'], ['citas', 'Citas'], ['inventario', 'Inventario'], ['proveedores', 'Proveedores'], ['finanzas', 'Finanzas'], ['reclamos', 'Reclamos'], ['marketing', 'Marketing'], ['petshop','Pedidos PET SHOP']];
    section.innerHTML = '<div class="page-head"><div><p class="eyebrow">Actualización en vivo</p><h1>Tableros</h1><p>Indicadores calculados con los registros disponibles en Supabase.</p></div></div>' +
      '<div class="toolbar panel" style="margin-bottom:14px"><label>Tablero <select id="dashboardModule">' + modules.map(function (x) { return '<option value="' + x[0] + '"' + (x[0] === module ? ' selected' : '') + '>' + x[1] + '</option>'; }).join('') + '</select></label>' +
      '<label>Desde <input id="dashboardFrom" type="date" value="' + html(from) + '"></label><label>Hasta <input id="dashboardTo" type="date" value="' + html(to) + '"></label></div>' +
      '<div class="stats">' + dashboardMetrics(module, from, to).map(function (x) { return '<div class="stat"><div class="label">' + x[0] + '</div><strong style="font-size:20px">' + x[1] + '</strong><small>Periodo seleccionado</small></div>'; }).join('') + '</div>' +
      '<div class="grid-2"><div class="panel"><h2>Alertas operativas</h2><p class="muted">' + ext.attentions.filter(function (a) { return a.vacuna_proxima && a.vacuna_proxima >= todayISO() && a.vacuna_proxima <= new Date(Date.now() + 30 * 86400000).toISOString().slice(0, 10); }).length + ' próximas dosis en 30 días · ' + ext.batches.filter(function (b) { return b.vence && b.vence < todayISO(); }).length + ' lotes vencidos · ' + ext.claims.filter(function (c) { return c.fecha_limite < todayISO() && c.estado !== 'Cerrado'; }).length + ' casos vencidos</p></div>' +
      '<div class="panel"><h2>Notas del tablero</h2><p class="muted">Retención y abandono se estiman con actividad de los últimos 12 meses. CLV se muestra como ingreso histórico promedio por cliente, no como pronóstico.</p></div></div>';
    ['dashboardModule', 'dashboardFrom', 'dashboardTo'].forEach(function (idValue) {
      var el = $('#' + idValue);
      if (el) el.addEventListener('change', renderDashboard);
    });
  }
  function renderExtras() {
    injectShell();
    renderAttention();
    renderBatchPanel();
    renderEnhancedAppointments();
    renderClaimCases();
    renderCampaigns();
    renderSupplierScores();
    renderObligations();
    renderDashboard();
    renderPetshopOrders();
    renderPharmacyCatalog();
  }

  function renderPharmacyCatalog() {
    var section = $('#view-farmacia');
    if (!section || !isManager()) return;
    var rows = (ext.catalog || []).filter(function (item) { return item.tipo_producto === 'farmacia'; });
    section.innerHTML = '<div class="page-head"><div><p class="eyebrow">Catálogo público conectado</p><h1>Farmacia veterinaria</h1><p>Administra aquí los productos que aparecen en la página. Los DEMO no se pueden comprar hasta reemplazar sus datos.</p></div><button class="btn primary" type="button" data-extra-action="pharmacy-new">＋ Agregar producto</button></div>' +
      '<div class="warning">Los productos de ejemplo están marcados DEMO y no admiten compras. No incluyas medicamentos, indicaciones ni precios hasta confirmar los datos reales. Para retirar un producto, desactívalo; así se conserva el historial de pedidos.</div>' +
      '<div class="table-card"><table><thead><tr><th>Producto</th><th>Categoría</th><th>Precio</th><th>Estado</th><th>Web</th><th></th></tr></thead><tbody>' +
      (rows.length ? rows.map(function (item) {
        return '<tr><td><b>' + html(item.nombre) + '</b><small class="subtext">SKU: ' + html(item.sku) + (item.descripcion ? ' · ' + html(item.descripcion) : '') + '</small></td><td>' + html(item.categoria || '—') + '</td><td>' + (item.es_demo ? 'Por definir' : money(item.precio)) + '</td><td>' + statusBadge(item.es_demo ? 'DEMO' : item.activo ? 'Activo' : 'Retirado', item.es_demo ? 'amber' : item.activo ? 'green' : 'red') + '</td><td>' + (item.activo ? 'Visible' : 'Oculto') + '</td><td class="actions"><button class="text-btn" data-extra-action="pharmacy-edit" data-id="' + html(item.sku) + '">Editar</button>' + (item.activo ? '<button class="text-btn danger" data-extra-action="pharmacy-toggle" data-id="' + html(item.sku) + '" data-active="false">Retirar</button>' : '<button class="text-btn" data-extra-action="pharmacy-toggle" data-id="' + html(item.sku) + '" data-active="true">Reactivar</button>') + '</td></tr>';
      }).join('') : '<tr><td colspan="6">' + window.empty('✚', 'Sin productos de farmacia', 'Agrega el catálogo real desde aquí. Los ejemplos se pueden reemplazar.') + '</td></tr>') +
      '</tbody></table></div>';
  }

  function openPharmacyProduct(item) {
    if (!isManager()) return notify('Solo administración y operación pueden editar el catálogo.');
    var existing = !!item;
    var data = item || {};
    var htmlForm = '<div class="form-grid"><div class="field"><label>Nombre *</label><input name="nombre" required maxlength="100" value="' + html(data.nombre || '') + '"></div>' +
      '<div class="field"><label>Categoría</label><input name="categoria" maxlength="50" value="' + html(data.categoria || 'Cuidado') + '"></div>' +
      '<div class="field"><label>Precio de venta (S/) *</label><input name="precio" type="number" min="0" step="0.01" required value="' + Number(data.precio || 0) + '"></div>' +
      '<div class="field"><label>Imagen (nombre de archivo o URL)</label><input name="imagen" maxlength="500" value="' + html(data.imagen || 'farmacia-producto-demo.svg') + '"></div>' +
      '<div class="field full"><label>Descripción</label><textarea name="descripcion" maxlength="300">' + html(data.descripcion || '') + '</textarea></div>' +
      (existing ? '<div class="field full"><label class="checkline"><input type="checkbox" name="es_demo" ' + (data.es_demo ? 'checked' : '') + '> Mantener marcado como DEMO (no se podrá comprar)</label></div><div class="field full"><label class="checkline"><input type="checkbox" name="activo" ' + (data.activo ? 'checked' : '') + '> Visible en la página pública</label></div>' : '<div class="field full"><label class="checkline"><input type="checkbox" name="es_demo" checked> Guardar como DEMO hasta completar datos reales</label></div>') +
      '</div>';
    window.openFormModal(existing ? 'Editar producto de farmacia' : 'Agregar producto de farmacia', htmlForm, async function (form) {
      var name = String(form.get('nombre') || '').trim();
      var demo = form.has('es_demo');
      var price = Number(form.get('precio') || 0);
      if (!name) return notify('Escribe el nombre del producto.');
      if (!demo && price <= 0) return notify('Indica un precio mayor a cero o deja marcado DEMO.');
      var sku = existing ? data.sku : 'farm-' + name.normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '').slice(0, 35) + '-' + Math.random().toString(36).slice(2, 6);
      var payload = { sku: sku, nombre: name, precio: demo ? 0 : price, imagen: String(form.get('imagen') || '').trim() || 'farmacia-producto-demo.svg', activo: existing ? form.has('activo') : true, tipo_producto: 'farmacia', categoria: String(form.get('categoria') || 'Cuidado').trim(), descripcion: String(form.get('descripcion') || '').trim(), es_demo: demo, updated_at: new Date().toISOString() };
      var result = existing ? await supa.from('petshop_catalog').update(payload).eq('sku', sku) : await supa.from('petshop_catalog').insert(payload);
      if (result.error) return notify('No se guardó el producto: ' + result.error.message);
      window.closeModal();
      await reloadAll();
      notify(existing ? 'Producto actualizado.' : 'Producto agregado.');
    });
  }

  async function setPharmacyProductActive(sku, active) {
    if (!isManager()) return notify('Solo administración y operación pueden editar el catálogo.');
    var result = await supa.from('petshop_catalog').update({ activo: active, updated_at: new Date().toISOString() }).eq('sku', sku).eq('tipo_producto', 'farmacia');
    if (result.error) return notify('No se pudo actualizar el producto: ' + result.error.message);
    await reloadAll();
    notify(active ? 'Producto visible en la web.' : 'Producto retirado de la web; el historial se conserva.');
  }

  function renderPetshopOrders() {
    var section = $('#view-pedidosPetshop');
    if (!section || !isManager()) return;
    var orders = ext.orders || [];
    var search = $('#petshopOrderSearch') ? $('#petshopOrderSearch').value.trim().toLowerCase() : '';
    var status = $('#petshopOrderStatus') ? $('#petshopOrderStatus').value : '';
    var from = $('#petshopOrderFrom') ? $('#petshopOrderFrom').value : '';
    var to = $('#petshopOrderTo') ? $('#petshopOrderTo').value : '';
    var method = $('#petshopOrderMethod') ? $('#petshopOrderMethod').value : '';
    var filtered = orders.filter(function (o) {
      var line = [o.codigo,o.nombres,o.apellidos,o.dni,o.celular].join(' ').toLowerCase();
      return (!search || line.indexOf(search)>=0) && (!status || o.estado===status) && (!method || o.metodo_pago===method) && (!from || o.created_at.slice(0,10)>=from) && (!to || o.created_at.slice(0,10)<=to);
    });
    var count = function (s) { return orders.filter(function (o) { return o.estado === s; }).length; };
    var verified = orders.filter(function (o) { return ['Pago verificado','En preparación','Enviado','Entregado'].indexOf(o.estado)>=0; }).reduce(function (n,o) { return n+Number(o.total||0); },0);
    section.innerHTML = '<div class="page-head"><div><p class="eyebrow">Ventas de la tienda en línea</p><h1>Pedidos Pet Shop</h1><p>Pedidos persistentes conectados con la tienda. Los comprobantes se mantienen privados.</p></div></div>' +
      '<div class="stats">' + [['Total',orders.length],['Pendiente de verificación',count('Pendiente de verificación de pago')],['Pago verificado',count('Pago verificado')],['En preparación',count('En preparación')],['Enviados',count('Enviado')],['Entregados',count('Entregado')],['Ventas verificadas',money(verified)]].map(function(x){return '<div class="stat"><div class="label">'+x[0]+'</div><strong>'+x[1]+'</strong></div>';}).join('') + '</div>' +
      '<div class="panel"><div class="toolbar"><label>Buscar <input id="petshopOrderSearch" value="'+html(search)+'" placeholder="Código, nombre, DNI o celular"></label><label>Estado <select id="petshopOrderStatus"><option value="">Todos</option>'+['Pendiente de evidencia','Pendiente de verificación de pago','Pago verificado','En preparación','Enviado','Entregado','Cancelado'].map(function(s){return '<option'+(status===s?' selected':'')+'>'+s+'</option>';}).join('')+'</select></label><label>Pago <select id="petshopOrderMethod"><option value="">Todos</option>'+['Yape','Transferencia BCP'].map(function(s){return '<option'+(method===s?' selected':'')+'>'+s+'</option>';}).join('')+'</select></label><label>Desde <input type="date" id="petshopOrderFrom" value="'+html(from)+'"></label><label>Hasta <input type="date" id="petshopOrderTo" value="'+html(to)+'"></label></div><div class="table-card"><table><thead><tr><th>Código / fecha</th><th>Cliente / contacto</th><th>DNI</th><th>Productos</th><th>Total</th><th>Pago</th><th>Estado / comprobante</th><th></th></tr></thead><tbody>'+ (filtered.map(function(o){var products=ext.orderItems.filter(function(i){return i.pedido_id===o.id;}).map(function(i){return i.nombre+' × '+i.cantidad;}).join(', ');return '<tr><td><b>'+html(o.codigo)+'</b><small class="subtext">'+dateLabel(o.created_at)+'</small></td><td>'+html(o.nombres+' '+o.apellidos)+'<small class="subtext">'+html(o.celular)+'</small></td><td>'+html(o.dni)+'</td><td class="subtext">'+html(products||'Sin detalle')+'</td><td>'+money(o.total)+'</td><td>'+html(o.metodo_pago)+'</td><td>'+statusBadge(o.estado,o.estado==='Pendiente de verificación de pago'?'amber':'')+'<small class="subtext">'+(o.comprobante_ruta?'Comprobante privado':'Sin comprobante')+'</small></td><td><button class="text-btn" data-extra-action="petshop-order-open" data-id="'+html(o.id)+'">Ver detalle</button></td></tr>';}).join('') || '<tr><td colspan="8">'+window.empty('▣','No hay pedidos con estos filtros','Cuando un cliente termine su compra, aparecerá aquí.')+'</td></tr>')+'</tbody></table></div></div>';
    ['petshopOrderSearch','petshopOrderStatus','petshopOrderFrom','petshopOrderTo','petshopOrderMethod'].forEach(function(id){var el=$('#'+id);if(!el)return;if(id==='petshopOrderSearch')el.addEventListener('input',function(){var pos=this.selectionStart;renderPetshopOrders();var next=$('#petshopOrderSearch');next.focus();next.setSelectionRange(pos,pos);});else el.addEventListener('change',renderPetshopOrders);});
  }

  async function openPetshopOrder(idValue) {
    if (!isManager()) return;
    var o = ext.orders.find(function (x) { return x.id === idValue; }); if (!o) return;
    var itemsRes = await supa.from('petshop_order_items').select('*').eq('pedido_id',o.id);
    if (itemsRes.error) return notify('No se pudieron cargar los productos: '+itemsRes.error.message);
    var historyRes = await supa.from('petshop_order_status_history').select('*').eq('pedido_id',o.id).order('created_at',{ascending:true});
    if (historyRes.error) return notify('No se pudo cargar el historial del pedido: '+historyRes.error.message);
    var signed='';
    if(o.comprobante_ruta){var file=await supa.storage.from('petshop-payment-proofs').createSignedUrl(o.comprobante_ruta,120);if(!file.error)signed=file.data.signedUrl;}
    var actions='';
    if(o.estado==='Pendiente de verificación de pago')actions='<button class="btn primary" data-extra-action="petshop-order-status" data-id="'+html(o.id)+'" data-status="Pago verificado">Verificar pago</button><button class="btn danger" data-extra-action="petshop-order-status" data-id="'+html(o.id)+'" data-status="Cancelado">Cancelar pedido</button>';
    else if(o.estado==='Pago verificado')actions='<button class="btn primary" data-extra-action="petshop-order-status" data-id="'+html(o.id)+'" data-status="En preparación">Pasar a preparación</button>';
    else if(o.estado==='En preparación')actions='<button class="btn primary" data-extra-action="petshop-order-status" data-id="'+html(o.id)+'" data-status="Enviado">Marcar enviado</button>';
    else if(o.estado==='Enviado')actions='<button class="btn primary" data-extra-action="petshop-order-status" data-id="'+html(o.id)+'" data-status="Entregado">Marcar entregado</button>';
    var proofPreview=signed&&o.comprobante_tipo&&o.comprobante_tipo.indexOf('image/')===0?'<a href="'+html(signed)+'" target="_blank" rel="noopener"><img src="'+html(signed)+'" alt="Comprobante privado de '+html(o.codigo)+'" style="display:block;max-width:100%;max-height:360px;object-fit:contain;margin:12px auto;border-radius:10px"></a><a class="btn" href="'+html(signed)+'" target="_blank" rel="noopener">Abrir comprobante</a>':signed?'<a class="btn" href="'+html(signed)+'" target="_blank" rel="noopener">Abrir PDF privado</a>':'<p class="muted">No hay evidencia adjunta.</p>';
    var historyHtml=(historyRes.data||[]).map(function(h){return '<div class="timeline-item"><small>'+dateLabel(h.created_at)+' · '+html(h.cambiado_por?'Personal ANDARA':'Sistema')+'</small><p>'+html(h.estado_anterior||'Inicio')+' → <b>'+html(h.estado_nuevo)+'</b>'+ (h.nota?' · '+html(h.nota):'')+'</p></div>';}).join('');
    window.openInfoModal('Pedido '+o.codigo,'<div class="detail-grid"><div class="detail-box"><small>Cliente</small><b>'+html(o.nombres+' '+o.apellidos)+'</b></div><div class="detail-box"><small>DNI · celular</small><b>'+html(o.dni+' · '+o.celular)+'</b></div><div class="detail-box"><small>Correo</small><b>'+html(o.correo)+'</b></div><div class="detail-box"><small>Envío</small><b>'+html([o.direccion,o.distrito,o.provincia,o.departamento,o.referencia].filter(Boolean).join(', '))+'</b></div><div class="detail-box"><small>Método / fecha</small><b>'+html(o.metodo_pago)+' · '+dateLabel(o.created_at)+'</b></div><div class="detail-box"><small>Total / estado</small><b>'+money(o.total)+' · '+html(o.estado)+'</b></div></div><div class="panel" style="margin-top:14px"><h2>Productos</h2>'+itemsRes.data.map(function(i){return '<div class="timeline-item"><b>'+html(i.nombre)+'</b> · '+html(i.cantidad)+' × '+money(i.precio_unitario)+' = '+money(i.subtotal)+'</div>';}).join('')+'</div><div class="panel" style="margin-top:14px"><h2>Comprobante de pago</h2>'+proofPreview+'</div><div class="panel" style="margin-top:14px"><h2>Historial del pedido</h2>'+historyHtml+'</div><div class="quick" style="margin-top:14px">'+actions+'</div>');
  }
  async function setPetshopOrderStatus(idValue,status) {
    if (!isManager()) return notify('Solo administración y operación pueden actualizar pedidos.');
    if(status==='Pago verificado'&&!confirm('Confirma que revisaste el comprobante y el dinero ingresó a la cuenta.'))return;
    var result=await supa.rpc('petshop_actualizar_estado',{p_pedido_id:idValue,p_estado:status,p_nota:''});
    if(result.error)return notify('No se actualizó el pedido: '+result.error.message);
    await reloadAll(); notify('Pedido actualizado: '+status+'.');
  }

  function openClientExtraDetail(clientId) {
    var c = db.clients.find(function (x) { return x.id === clientId; });
    if (!c) return;
    baseClientDetail(clientId);
    var body = $('#modalBody');
    if (!body) return;
    var score = rfm(c);
    var vaccineHistory = (c.pets || []).reduce(function (all, p) {
      return all.concat((p.services || []).filter(function (s) { return /vacun|desparas/i.test((s.kind || '') + ' ' + (s.name || '')); }).map(function (s) { return '<div class="timeline-item"><small>' + dateLabel(s.date) + '</small><p><b>' + html(p.name) + ' · ' + html(s.kind || 'Servicio') + '</b> ' + html(s.name || '') + (s.nextDate ? ' · Próxima: ' + dateLabel(s.nextDate) : '') + '</p></div>'; }));
    }, []).join('');
    body.insertAdjacentHTML('beforeend',
      '<div class="panel" style="margin-top:14px"><div class="panel-head"><div><h2>Plan de puntos</h2><small class="muted">1 punto por cada S/ 10 cobrados en atención</small></div>' + (isManager() ? '<button class="btn small" type="button" data-extra-action="loyalty-redeem" data-id="' + html(clientId) + '">Canjear puntos</button>' : '') + '</div><div class="detail-box"><small>Saldo disponible</small><b>' + loyaltyPoints(clientId) + ' puntos</b></div></div>' +
      '<div class="panel" style="margin-top:14px"><h2>Scoring RFM</h2><div class="detail-grid"><div class="detail-box"><small>Segmento</small><b>' + html(score.segment) + ' · ' + score.score + '/15</b></div><div class="detail-box"><small>Recencia / frecuencia / valor</small><b>' + score.recency + ' días · ' + score.frequency + ' registros · ' + money(score.monetary) + '</b></div></div>' +
      '<h2 style="margin-top:14px">Consentimiento comercial</h2><div class="detail-grid"><div class="detail-box"><small>Autorizado</small><b>' + (consented(c, 'WhatsApp') || consented(c, 'Correo electrónico') || consented(c, 'Llamada') ? 'Sí, para ' + html(c.consents.channel) : 'No') + '</b></div><div class="detail-box"><small>Fecha / finalidad</small><b>' + dateLabel(c.consents.date) + ' · ' + html(c.consents.purpose || '—') + '</b></div></div>' +
      '<h2 style="margin-top:14px">Peso e historial de vacunas / desparasitación</h2>' +
      (c.pets || []).map(function (p) { return '<div class="detail-box" style="margin-top:8px"><small>' + html(p.name) + ' · Peso actual</small><b>' + (p.weightKg ? html(p.weightKg) + ' kg' : 'Sin peso registrado') + '</b>' + ((p.services || []).filter(function (s) { return /vacun|desparas/i.test((s.kind || '') + ' ' + (s.name || '')); }).map(function (s) { return '<div class="timeline-item"><small>' + dateLabel(s.date) + '</small><p>' + html(s.kind) + ': ' + html(s.name) + (s.nextDate ? ' · próxima ' + dateLabel(s.nextDate) : '') + '</p></div>'; }).join('') || '<small class="subtext">Aún no hay vacuna o desparasitación en la historia.</small>') + '</div>'; }).join('') + '</div>');
  }

  function openPointsForm(ownerId) {
    var balance = loyaltyPoints(ownerId);
    if (!isManager() || balance < 1) return notify('El cliente no tiene puntos disponibles para canjear.');
    window.openFormModal('Canjear puntos de fidelidad',
      '<div class="form-grid"><div class="field"><label>Saldo disponible</label><input value="' + balance + ' puntos" disabled></div><div class="field"><label>Puntos a canjear *</label><input name="puntos" type="number" min="1" max="' + balance + '" step="1" required></div><div class="field full"><label>Motivo o beneficio aplicado *</label><input name="motivo" required maxlength="180" placeholder="Descuento, producto o beneficio"></div></div>',
      async function (f) {
        var response = await supa.rpc('crm_canjar_puntos', { p_propietario_id: ownerId, p_puntos: Number(f.get('puntos')), p_motivo: f.get('motivo').trim() });
        if (response.error) return notify('No se registró el canje: ' + response.error.message);
        window.closeModal();
        await loadExtraData();
        notify('Canje registrado. Nuevo saldo: ' + response.data + ' puntos.');
        openClientExtraDetail(ownerId);
      });
  }

  function bindActions() {
    document.body.addEventListener('click', function (event) {
      var target = event.target.closest('[data-extra-action]');
      if (!target) return;
      var action = target.dataset.extraAction;
      var idValue = target.dataset.id;
      if (action === 'inventory-move') openInventoryMove();
      else if (action === 'campaign-new') { showView('marketing'); $('#campaignForm').scrollIntoView({ behavior: 'smooth', block: 'start' }); }
      else if (action === 'campaign-draft') {
        var f = $('#campaignForm');
        f.elements.mensaje.value = proposalText(f.elements.segmento.value, f.elements.objetivo.value || 'fomentar la prevención', f.elements.oferta.value || 'Consulta los servicios disponibles', f.elements.canal.value);
        updateEligible();
      }
      else if (action === 'campaign-approve') approveCampaign(idValue);
      else if (action === 'campaign-simulate') simulateCampaign(idValue);
      else if (action === 'claim-new') openClaimForm();
      else if (action.indexOf('claim-edit-') === 0) openClaimForm(ext.claims.find(function (x) { return x.id === action.slice(11); }));
      else if (action === 'finance-new') openObligation();
      else if (action === 'finance-pay') payObligation(idValue);
      else if (action === 'loyalty-redeem') openPointsForm(idValue);
      else if (action === 'appointment-new') openScheduleForm(null);
      else if (action === 'appointment-schedule' || action === 'appointment-reschedule') openScheduleForm(ext.appointments.find(function (x) { return x.id === idValue; }));
      else if (action === 'appointment-cancel') updateAppointment(idValue, { status: 'Cancelada' }, 'Cita cancelada.');
      else if (action === 'appointment-noshow') updateAppointment(idValue, { no_show: true, status: 'Inasistencia' }, 'Inasistencia registrada.');
      else if (action === 'appointment-reminder') updateAppointment(idValue, { reminder_status: 'Simulado' }, 'Recordatorio marcado como simulado; no se envió mensaje.');
      else if (action === 'petshop-order-open') openPetshopOrder(idValue);
      else if (action === 'petshop-order-status') setPetshopOrderStatus(idValue,target.dataset.status);
      else if (action === 'pharmacy-new') openPharmacyProduct(null);
      else if (action === 'pharmacy-edit') openPharmacyProduct(ext.catalog.find(function (item) { return item.sku === idValue; }));
      else if (action === 'pharmacy-toggle') setPharmacyProductActive(idValue, target.dataset.active === 'true');
    });
    var appointmentHead = $('#view-citas .page-head .toolbar');
    if (appointmentHead && !$('#appointmentAddBtn')) appointmentHead.insertAdjacentHTML('beforeend', byRoleButton('＋ Nueva cita', 'appointment-new'));
  }

  // Captura el peso del alta de mascota antes del guardado del módulo base.
  function injectWeightField() {
    var form = $('#registerForm');
    if (!form || $('#petWeight')) return;
    var photo = $('#rPhoto');
    var parent = photo ? photo.closest('.field') : null;
    var field = document.createElement('div');
    field.className = 'field';
    field.innerHTML = '<label for="petWeight">Peso actual (kg)</label><input id="petWeight" name="petWeight" type="number" min="0.01" step="0.001" placeholder="Ej. 4.250">';
    if (parent) parent.parentNode.insertBefore(field, parent);
    else form.querySelector('.form-grid').appendChild(field);
    form.addEventListener('submit', function () {
      pendingWeight = { name: form.elements.petName ? form.elements.petName.value.trim() : '', weight: Number(form.elements.petWeight.value || 0) };
    }, true);
  }

  // Extiende las compras actuales con fechas de entrega para medir cumplimiento.
  window.openPurchase = openEnhancedPurchase;

  // Las vistas y los módulos base siguen funcionando; tras guardar se sincronizan los nuevos datos.
  window.renderAll = function () {
    baseRenderAll();
    renderExtras();
  };
  window.showView = function (name) {
    if (name === 'pedidosPetshop' && !isManager()) return notify('Esta sección es privada para el personal autorizado.');
    if (name === 'farmacia' && !isManager()) return notify('Esta sección es privada para el personal autorizado.');
    baseShowView(name);
    renderExtras();
  };
  window.save = async function () {
    if (pendingWeight && pendingWeight.weight > 0) {
      for (var ci = db.clients.length - 1; ci >= 0; ci -= 1) {
        var c = db.clients[ci];
        if (c.name === $('#registerForm').elements.owner.value.trim()) {
          for (var pi = c.pets.length - 1; pi >= 0; pi -= 1) {
            if (c.pets[pi].name === pendingWeight.name && !c.pets[pi].weightKg) { c.pets[pi].weightKg = pendingWeight.weight; break; }
          }
          break;
        }
      }
      pendingWeight = null;
    }
    var ok = await baseSave();
    if (ok) await loadExtraData();
    return ok;
  };
  window.clientDetail = openClientExtraDetail;
  window.openCRM = async function (session) {
    await baseOpenCRM(session);
    if (session && !$('#authScreen').hidden) { stopLive(); return; }
    if (session) {
      await loadExtraData();
      startLive();
    } else stopLive();
  };

  injectShell();
  injectWeightField();
  bindActions();
  injectShell();
})();
