// Revision explicita de aportes ETL. La autorizacion real se verifica en PostgreSQL.
export function mountRevisionETL(panel, client, active, onComplete) {
  const el = (tag, text, cls) => {
    const node = document.createElement(tag);
    if (text !== undefined) node.textContent = text;
    if (cls) node.className = cls;
    return node;
  };
  const button = (text, cls = 'secondary') => {
    const node = el('button', text, cls);
    node.type = 'button';
    return node;
  };
  panel.classList.add('etl-review');
  panel.append(el('h2', 'Revisión por lotes ETL'),
    el('p', 'Contrasta cada ficha con el documento y selecciona las que hayas revisado. No se autoriza publicación.', 'muted'));
  const lotLabel = el('label', 'Lote departamental');
  const lots = el('select');
  lotLabel.append(lots);
  const status = el('p', 'Consultando lotes…', 'muted');
  status.setAttribute('role', 'status');
  const controls = el('div', undefined, 'etl-controls');
  controls.hidden = true;
  const pageBar = el('div', undefined, 'etl-actions');
  const previous = button('Anterior'), next = button('Siguiente');
  const count = el('span');
  pageBar.append(previous, count, next);
  const selectionBar = el('div', undefined, 'etl-actions');
  const selectVisible = button('Seleccionar fichas visibles'), clear = button('Limpiar selección');
  const selectedCount = el('strong', '0 seleccionadas');
  selectedCount.setAttribute('aria-live', 'polite');
  selectionBar.append(selectVisible, clear, selectedCount);
  const list = el('div', undefined, 'etl-list');
  const noteLabel = el('label', 'Justificación de la decisión');
  const note = el('textarea');
  note.maxLength = 2000;
  note.rows = 3;
  noteLabel.append(note);
  const confirmationLabel = el('label', undefined, 'etl-check');
  const confirmation = el('input');
  confirmation.type = 'checkbox';
  confirmationLabel.append(confirmation, el('span', 'Confirmo que he revisado las fichas seleccionadas y su fuente documental.'));
  const actions = el('div', undefined, 'etl-actions');
  const approve = button('Aprobar selección', 'primary'), reject = button('Rechazar selección');
  actions.append(approve, reject);
  controls.append(pageBar, selectionBar, list, noteLabel, confirmationLabel, actions);
  panel.append(lotLabel, status, controls);

  let current = null, rows = [], offset = 0, total = 0, busy = false, request = 0;
  let selected = new Set(), checks = new Map();
  const isActive = () => active() && panel.isConnected;

  function resetSelection() {
    selected = new Set();
    confirmation.checked = false;
    note.value = '';
  }
  function sync() {
    selectedCount.textContent = selected.size + ' seleccionadas';
    const allowed = !busy && selected.size > 0 && confirmation.checked && !!note.value.trim();
    approve.disabled = reject.disabled = !allowed;
    lots.disabled = busy;
    note.disabled = confirmation.disabled = busy;
    previous.disabled = busy || offset === 0;
    next.disabled = busy || offset + rows.length >= total;
    selectVisible.disabled = busy || rows.length === 0 || selected.size === rows.length;
    clear.disabled = busy || selected.size === 0;
    for (const [id, check] of checks) {
      check.checked = selected.has(id);
      check.disabled = busy;
    }
  }
  function renderRows() {
    list.replaceChildren();
    checks = new Map();
    for (const row of rows) {
      const label = el('label', undefined, 'etl-check etl-row');
      const check = el('input');
      check.type = 'checkbox';
      const body = el('span', undefined, 'etl-row-body');
      body.append(el('strong', row.nombre + ' · ' + row.departamento),
        el('span', row.id_ficha + ' · ' + (row.municipio || 'Municipio pendiente')),
        el('span', row.fuente + ' · ' + (row.pagina || 'Página pendiente')));
      if (row.homonimo_confirmado) body.append(el('span', 'Homónimo documentado', 'etl-homonym'));
      label.append(check, body);
      checks.set(row.aporte_id, check);
      check.onchange = () => {
        if (check.checked) selected.add(row.aporte_id); else selected.delete(row.aporte_id);
        confirmation.checked = false;
        sync();
      };
      list.append(label);
    }
    if (!rows.length) list.append(el('p', 'No quedan fichas revisables en esta página.'));
    count.textContent = (rows.length ? (offset + 1) + '–' + (offset + rows.length) : '0') + ' de ' + total;
    sync();
  }
  function renderLots(data, key) {
    lots.replaceChildren();
    const placeholder = el('option', 'Seleccionar lote');
    placeholder.value = '';
    lots.append(placeholder);
    for (const lot of data.lotes || []) {
      const value = JSON.stringify([lot.departamento, lot.id_ejecucion]);
      const option = el('option', lot.departamento + ' · ' + lot.id_ejecucion + ' · ' + lot.pendientes + ' pendientes');
      option.value = value;
      lots.append(option);
    }
    lots.value = key || '';
    if (!lots.value) lots.value = '';
  }
  async function load(key = '', start = 0) {
    const seq = ++request;
    busy = true;
    resetSelection();
    controls.hidden = true;
    sync();
    status.textContent = 'Consultando propuestas revisables…';
    try {
      const pair = key ? JSON.parse(key) : [null, null];
      const { data, error } = await client.rpc('listar_etl_revision', {
        p_departamento: pair[0], p_ejecucion: pair[1], p_desplazamiento: start
      });
      if (error) throw error;
      if (!isActive() || seq !== request) return;
      renderLots(data, key);
      current = lots.value ? pair : null;
      rows = current ? (data.fichas || []) : [];
      total = current ? Number(data.total) : 0;
      offset = start;
      if (current && total > 0 && offset >= total) {
        return load(key, Math.floor((total - 1) / 100) * 100);
      }
      controls.hidden = !current;
      status.textContent = current ? total + ' propuestas revisables en el lote.'
        : ((data.lotes || []).length ? 'Selecciona un lote para revisar.' : 'No hay lotes ETL pendientes que puedas revisar.');
      renderRows();
    } catch (error) {
      if (isActive() && seq === request) {
        current = null;
        controls.hidden = true;
        status.textContent = 'No fue posible consultar la revisión por lotes. La revisión individual sigue disponible. ' + (error.message || '');
      }
    } finally {
      if (isActive() && seq === request) { busy = false; sync(); }
    }
  }
  async function decide(decision) {
    if (busy || !current || !selected.size || !confirmation.checked || !note.value.trim()) return;
    const ids = rows.filter(row => selected.has(row.aporte_id)).map(row => row.aporte_id);
    if (!ids.length || ids.length !== selected.size) return;
    if (!window.confirm('¿Confirmar ' + (decision === 'aprobado' ? 'la aprobación' : 'el rechazo') + ' de ' + ids.length + ' propuestas revisadas? No se publicarán.')) return;
    busy = true;
    sync();
    status.textContent = 'Registrando la decisión…';
    try {
      const { data, error } = await client.rpc('revisar_lote_etl', {
        p_departamento: current[0], p_ejecucion: current[1],
        p_ids: ids, p_decision: decision, p_observacion: note.value.trim()
      });
      if (error) throw error;
      if (isActive()) await onComplete(data.procesadas + ' propuestas ' + (decision === 'aprobado' ? 'aprobadas' : 'rechazadas') + '. Ninguna publicación automática.');
    } catch (error) {
      if (isActive()) {
        status.textContent = 'No se pudo confirmar la operación. Recarga la bandeja antes de reintentar: ' + (error.message || 'Error');
        resetSelection();
        await load(lots.value, offset);
        status.textContent = 'Revisión actualizada. Consulta el estado antes de volver a seleccionar: ' + (error.message || 'Error');
      }
    } finally {
      if (isActive()) { busy = false; sync(); }
    }
  }
  lots.onchange = () => load(lots.value, 0);
  previous.onclick = () => load(lots.value, Math.max(0, offset - 100));
  next.onclick = () => load(lots.value, offset + 100);
  selectVisible.onclick = () => {
    selected = new Set(rows.map(row => row.aporte_id));
    confirmation.checked = false;
    sync();
  };
  clear.onclick = () => { resetSelection(); sync(); };
  confirmation.onchange = note.oninput = sync;
  approve.onclick = () => decide('aprobado');
  reject.onclick = () => decide('rechazado');
  void load();
}
