// Revision explicita de aportes ETL. La autorizacion real se verifica en PostgreSQL.
export function mountRevisionETL(panel, client, active, onComplete, mode = 'sitios') {
  const documental = mode.startsWith('documental-');
  const territorial = !documental && mode !== 'sitios';
  const proposing = mode === 'proponer' || mode === 'documental-proponer';
  const pageSize = documental ? 1 : 100;
  const rowKey = row => proposing ? (documental ? row.clave : row.id_ficha) : row.aporte_id;
  const etiquetas = {region:'Región',temporalidad:'Temporalidad',primer_reporte:'Primer reporte',
    hallazgos:'Hallazgos',antecedentes:'Antecedentes',historia:'Historia',arquitectura:'Arquitectura',
    distribucion_espacial:'Distribución espacial',bibliografia:'Bibliografía',monumentos:'Monumentos',
    juego_pelota:'Juego de pelota',edificios:'Edificios',arte_rupestre:'Arte rupestre',plazas:'Plazas'};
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
  panel.append(el('h2', documental ? (proposing ? 'Preparar documentación ETL por ficha' : 'Revisión documental por ficha ETL') : proposing ? 'Preparar propuestas territoriales ETL' : territorial ? 'Revisión territorial por lotes ETL' : 'Revisión por lotes ETL'),
    el('p', documental ? (proposing ? 'Reúne los candidatos de un sitio y envíalos a revisión independiente. Los campos ambiguos quedan pendientes.' : 'Contrasta la ficha con su fuente. Puedes seleccionar todos sus campos comprobados o solamente algunos. No se autoriza publicación.') : proposing ? 'Selecciona las concordancias documentales que deseas enviar a revisión. No se asignan municipios aún.' : territorial ? 'Contrasta el municipio propuesto con la ficha y el índice. Solo aprueba las coincidencias que hayas comprobado. No se publica.' : 'Contrasta cada ficha con el documento y selecciona las que hayas revisado. No se autoriza publicación.', 'muted'));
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
  const selectVisible = button(documental ? 'Seleccionar campos comprobados de esta ficha' : 'Seleccionar fichas visibles'), clear = button('Limpiar selección');
  const refresh = button('Actualizar bandeja');
  const selectedCount = el('strong', '0 seleccionadas');
  selectedCount.setAttribute('aria-live', 'polite');
  selectionBar.append(selectVisible);
  selectionBar.append(clear, selectedCount);
  const list = el('div', undefined, 'etl-list');
  const fichaInfo = el('div', undefined, 'site-body');
  const noteLabel = el('label', 'Justificación de la decisión');
  const note = el('textarea');
  note.maxLength = 2000;
  note.rows = 3;
  noteLabel.append(note);
  const confirmationLabel = el('label', undefined, 'etl-check');
  const confirmation = el('input');
  confirmation.type = 'checkbox';
  confirmationLabel.append(confirmation, el('span', proposing ? 'Confirmo que deseo enviar los candidatos seleccionados a revisión independiente.' : 'Confirmo que he contrastado cada elemento seleccionado con su fuente documental.'));
  const actions = el('div', undefined, 'etl-actions');
  const approve = button(proposing ? 'Enviar propuestas' : 'Aprobar selección', 'primary'), reject = button('Rechazar selección');
  actions.append(approve);
  if (!proposing) actions.append(reject);
  if (documental) {
    pageBar.append(refresh);
    controls.append(pageBar, fichaInfo, list, selectionBar);
  } else controls.append(pageBar, selectionBar, list);
  if (!proposing) controls.append(noteLabel);
  controls.append(confirmationLabel, actions);
  panel.append(lotLabel, status, controls);

  let current = null, rows = [], offset = 0, total = 0, busy = false, request = 0;
  let ficha = null, excluidos = [];
  let selected = new Set(), checks = new Map();
  const isActive = () => active() && panel.isConnected;

  function resetSelection() {
    selected = new Set();
    confirmation.checked = false;
    note.value = '';
  }
  function sync() {
    selectedCount.textContent = selected.size + (documental ? ' campos seleccionados' : ' seleccionadas');
    const allowed = !busy && selected.size > 0 && confirmation.checked && (proposing || !!note.value.trim());
    approve.disabled = reject.disabled = !allowed;
    lots.disabled = busy;
    note.disabled = confirmation.disabled = busy;
    previous.disabled = busy || offset === 0;
    next.disabled = busy || offset + (documental ? 1 : rows.length) >= total;
    refresh.disabled = busy;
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
    if (documental) {
      fichaInfo.replaceChildren();
      if (ficha) {
        fichaInfo.append(el('h3', ficha.nombre), el('p', ficha.id_ficha + ' · ' + ficha.sitio_id, 'muted'),
          el('p', ficha.fuente + ' · ' + (ficha.pagina || 'Páginas PDF: ' + ficha.pagina_inicio + '–' + ficha.pagina_fin)),
          el('p', rows.length + ' campos disponibles de esta ficha.'));
        if (excluidos.length) {
          const razones={requiere_contraste:'Requiere contraste',sin_texto:'Sin texto',marcador_documental:'Marcador documental',requiere_edicion:'Requiere edición'};
          const pendiente=el('details');
          pendiente.append(el('summary', excluidos.length + ' campos no disponibles para revisión automática'));
          const ul=el('ul');
          for(const item of excluidos) ul.append(el('li',(etiquetas[item.campo]||item.campo)+' · '+(razones[item.estado_preparacion]||item.estado_preparacion)));
          pendiente.append(ul); fichaInfo.append(pendiente);
        }
      }
    }
    for (const row of rows) {
      const label = el('label', undefined, 'etl-check etl-row');
      const check = el('input');
      check.type = 'checkbox';
      const body = el('span', undefined, 'etl-row-body');
      if (documental) body.append(el('strong', etiquetas[row.campo] || row.campo));
      else body.append(el('strong', row.nombre + ' · ' + row.departamento),
        el('span', row.id_ficha + ' · ' + (territorial ? 'Municipio candidato: ' : '') + (row.municipio || 'Municipio pendiente')),
        el('span', row.fuente + ' · ' + (row.pagina || 'Página pendiente')));
      if (documental) {
        const proposal = row.propuesta || {};
        const v = el('span', 'Propuesta: ' + (proposal.valor ?? ((proposal.estado || '') + ' · ' + (proposal.evidencia || ''))));
        v.style.whiteSpace = 'pre-wrap'; v.style.overflowWrap = 'anywhere'; body.append(v);
        if (row.evidencia && row.evidencia !== proposal.valor) {
          const raw = el('span', 'Texto original: ' + row.evidencia); raw.style.whiteSpace = 'pre-wrap'; raw.style.overflowWrap = 'anywhere'; body.append(raw);
        }
        if (row.contraste != null) body.append(el('span', 'Tabla: ' + row.contraste));

      }
      if (territorial) body.append(el('span', 'Vigente: ' + (row.municipio_actual || 'Pendiente')),
        el('span', 'Ficha: ' + row.desde_ficha), el('span', 'Índice: ' + row.desde_indice));
      if (row.homonimo_confirmado) body.append(el('span', 'Homónimo documentado', 'etl-homonym'));
      label.append(check, body);
      checks.set(rowKey(row), check);
      check.onchange = () => {
        if (check.checked) selected.add(rowKey(row)); else selected.delete(rowKey(row));
        confirmation.checked = false;
        sync();
      };
      list.append(label);
    }
    if (!rows.length) list.append(el('p', 'No quedan fichas revisables en esta página.'));
    count.textContent = documental ? 'Ficha ' + (rows.length ? offset+1 : 0) + ' de ' + total : (rows.length ? (offset + 1) + '–' + (offset + rows.length) : '0') + ' de ' + total;
    sync();
  }
  function renderLots(data, key) {
    lots.replaceChildren();
    const placeholder = el('option', 'Seleccionar lote');
    placeholder.value = '';
    lots.append(placeholder);
    for (const lot of data.lotes || []) {
      const value = JSON.stringify([lot.departamento, lot.id_ejecucion]);
      const option = el('option', lot.departamento + ' · ' + lot.id_ejecucion + ' · ' + (documental ? lot.fichas_pendientes + ' fichas / ' + lot.pendientes + ' campos' : lot.pendientes + (proposing ? ' candidatas' : ' pendientes')));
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
      const { data, error } = await client.rpc(documental ? 'listar_etl_documentacion_ficha' : territorial ? 'listar_etl_territorio' : 'listar_etl_revision', {
        ...((territorial || documental) ? {p_modo: proposing ? 'proponer' : 'revisar'} : {}),
        p_departamento: pair[0], p_ejecucion: pair[1], p_desplazamiento: start
      });
      if (error) throw error;
      if (!isActive() || seq !== request) return;
      renderLots(data, key);
      current = lots.value ? pair : null;
      rows = current ? (data.fichas || []) : [];
      total = current ? Number(data.total) : 0;
      ficha = documental && current ? data.ficha : null;
      excluidos = documental && current ? (data.excluidos || []) : [];
      offset = start;
      if (current && total > 0 && offset >= total) {
        return load(key, Math.floor((total - 1) / pageSize) * pageSize);
      }
      controls.hidden = !current;
      status.textContent = current ? (documental ? total + ' fichas · ' + data.total_campos + ' campos pendientes en el lote.' : total + (proposing ? ' coincidencias elegibles en el lote.' : ' propuestas revisables en el lote.'))
        : ((data.lotes || []).length ? 'Selecciona un lote para revisar.' : (proposing ? 'No hay candidatos nuevos para proponer.' : 'No hay lotes ETL pendientes que puedas revisar.'));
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
    if (busy || !current || !selected.size || !confirmation.checked || (!proposing && !note.value.trim())) return;
    const ids = rows.filter(row => selected.has(rowKey(row))).map(rowKey);
    if (!ids.length || ids.length !== selected.size) return;
    if (!window.confirm(proposing ? '¿Enviar ' + ids.length + ' propuestas a revisión independiente? No se modificarán fichas ni se publicarán.' : '¿Confirmar ' + (decision === 'aprobado' ? 'la aprobación' : 'el rechazo') + ' de ' + ids.length + ' propuestas revisadas? No se publicarán.')) return;
    busy = true;
    sync();
    status.textContent = 'Registrando la decisión…';
    try {
      const rpc = documental ? (proposing ? 'proponer_lote_documental' : 'revisar_lote_documental') : proposing ? 'proponer_lote_territorial' : territorial ? 'revisar_lote_territorial' : 'revisar_lote_etl';
      const { data, error } = await client.rpc(rpc, {
        p_departamento: current[0], p_ejecucion: current[1], ...(documental && proposing ? {p_claves: ids} : {p_ids: ids}),
        ...(proposing ? {} : {p_decision: decision, p_observacion: note.value.trim()})
      });
      if (error) throw error;
      if (isActive()) {
        const mensaje = data.procesadas + ' propuestas ' + (proposing ? 'enviadas (pendientes de revisión)' : decision === 'aprobado' ? 'aprobadas' : 'rechazadas') + '. Ninguna publicación automática.';
        if (documental) {
          // Al terminar todos los campos de una ficha, el mismo índice
          // apunta a la siguiente; si quedan campos, conserva la ficha.
          await load(lots.value, offset);
          if(isActive()) status.textContent = mensaje + ' ' + status.textContent;
        } else await onComplete(mensaje);
      }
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
  previous.onclick = () => load(lots.value, Math.max(0, offset - pageSize));
  next.onclick = () => load(lots.value, offset + pageSize);
  refresh.onclick = () => load(lots.value, offset);
  selectVisible.onclick = () => {
    if (documental && !window.confirm('¿Confirmas que has comprobado los '+rows.length+' campos de esta ficha con la fuente? Puedes desmarcar los que no procedan.')) return;
    selected = new Set(rows.map(rowKey));
    confirmation.checked = false;
    sync();
  };
  clear.onclick = () => { resetSelection(); sync(); };
  confirmation.onchange = note.oninput = sync;
  approve.onclick = () => decide('aprobado');
  reject.onclick = () => decide('rechazado');
  void load();
}
