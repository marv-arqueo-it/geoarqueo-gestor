// El lote autoriza copias públicas; PostgreSQL verifica roles, trazabilidad y la vista previa.
export function mountPublicacionETL(panel, client, active, onComplete) {
  const el = (tag, text, cls) => {
    const n = document.createElement(tag);
    if (text !== undefined) n.textContent = text;
    if (cls) n.className = cls;
    return n;
  };
  const button = (label, cls = 'secondary') => {
    const b = el('button', label, cls); b.type = 'button'; return b;
  };
  panel.classList.add('etl-review');
  panel.append(el('h2','Autorización de publicaciones ETL por lotes'),
    el('p','Autoriza solo nombre, identificador y territorio de las fichas seleccionadas. Geometría nula; sin fotografías ni fuentes. No actualiza el geoportal.', 'muted'));
  const label = el('label','Lote departamental'), lots = el('select');
  label.append(lots);
  const status = el('p','Consultando…','muted'); status.setAttribute('role','status');
  const controls = el('div',undefined,'etl-controls'); controls.hidden = true;
  const page = el('div',undefined,'etl-actions');
  const prev = button('Anterior'), next = button('Siguiente'), count = el('span');
  page.append(prev,count,next);
  const depLabel = el('label',undefined,'etl-check'), dep = el('input'); dep.type='checkbox';
  depLabel.append(dep, el('span','Permitir también fichas sin municipio: solo ubicación departamental, nunca ubicación arqueológica.'));
  const bar=el('div',undefined,'etl-actions'), select=button('Seleccionar con municipio'),
    all=button('Seleccionar visibles'), clear=button('Limpiar selección'), selectedCount=el('strong','0 seleccionadas');
  selectedCount.setAttribute('aria-live','polite'); bar.append(select,all,clear,selectedCount);
  const list=el('div',undefined,'etl-list');
  const noteLabel=el('label','Justificación de autorización'), note=el('textarea');note.maxLength=2000;note.rows=3;noteLabel.append(note);
  const confirmLabel=el('label',undefined,'etl-check'), checked=el('input');checked.type='checkbox';
  confirmLabel.append(checked,el('span','Confirmo que revisé la información pública de todas las fichas seleccionadas y autorizo su difusión.'));
  const authorize=button('Autorizar selección','primary');
  controls.append(page,depLabel,bar,list,noteLabel,confirmLabel,authorize);
  panel.append(label,status,controls);
  let rows=[], selected=new Set(), checks=new Map(), current=null, total=0, offset=0,busy=false, seq=0;
  const alive=()=>active()&&panel.isConnected;
  const municipal=r=>r.contenido.precision_geografica==='municipal';
  const allowed=r=>municipal(r)||dep.checked;
  const chosen=()=>rows.filter(r=>selected.has(r.sitio_id));
  function reset(){selected=new Set();dep.checked=false;checked.checked=false;note.value='';}
  function sync(){
    const chosenRows=chosen(), municipalCount=chosenRows.filter(municipal).length;
    selectedCount.textContent=chosenRows.length+' seleccionadas · '+municipalCount+' municipales · '+(chosenRows.length-municipalCount)+' departamentales';
    lots.disabled=busy;prev.disabled=busy||offset===0;next.disabled=busy||offset+rows.length>=total;
    dep.disabled=checked.disabled=note.disabled=busy;
    select.disabled=busy||!rows.some(municipal);all.disabled=busy||!dep.checked||!rows.length;
    clear.disabled=busy||!selected.size;
    authorize.disabled=busy||!current||!chosenRows.length||!chosenRows.every(allowed)||!checked.checked||!note.value.trim();
    for(const r of rows){const c=checks.get(r.sitio_id);if(c){c.disabled=busy||!allowed(r);c.checked=selected.has(r.sitio_id);}}
  }
  function render(){
    list.replaceChildren();checks=new Map();
    for(const r of rows){
      const c=r.contenido, line=el('label',undefined,'etl-check etl-row'), check=el('input');check.type='checkbox';
      const body=el('span',undefined,'etl-row-body');
      body.append(el('strong',c.nombre+' · '+c.departamento),
        el('span',c.id),el('span',c.municipio?'Municipio: '+c.municipio+' · precisión municipal':'Municipio pendiente · precisión departamental'),
        el('span','Geometría: nula'));
      line.append(check,body);list.append(line);checks.set(r.sitio_id,check);
      check.onchange=()=>{if(check.checked&&allowed(r))selected.add(r.sitio_id);else selected.delete(r.sitio_id);checked.checked=false;sync();};
    }
    count.textContent=(rows.length?(offset+1)+'–'+(offset+rows.length):'0')+' de '+total;
    sync();
  }
  async function load(key='',start=0){
    const call=++seq;busy=true;reset();controls.hidden=true;sync();status.textContent='Consultando copias elegibles…';
    try {
      const pair=key?JSON.parse(key):[null,null];
      const {data,error}=await client.rpc('listar_etl_publicacion',{p_departamento:pair[0],p_ejecucion:pair[1],p_desplazamiento:start});
      if(error)throw error;
      if(!alive()||call!==seq)return;
      lots.replaceChildren();const blank=el('option','Seleccionar lote');blank.value='';lots.append(blank);
      for(const l of data.lotes||[]){
        const o=el('option',l.departamento+' · '+l.id_ejecucion+' · '+l.municipales+' municipales / '+l.departamentales+' departamentales');
        o.value=JSON.stringify([l.departamento,l.id_ejecucion]);lots.append(o);
      }
      lots.value=key;current=lots.value?pair:null;
      rows=current?data.fichas:[];total=current?Number(data.total):0;offset=start;
      if(current&&total>0&&offset>=total)return load(key,Math.floor((total-1)/100)*100);
      controls.hidden=!current;
      status.textContent=current?total+' fichas elegibles sin autorización previa.':(data.lotes?.length?'Selecciona un lote.':'No hay nuevas fichas elegibles. Las concordancias sin validar y los cambios pendientes no se incluyen.');
      render();
    }catch(e){if(alive()&&call===seq){current=null;controls.hidden=true;status.textContent='No se pudo consultar: '+(e.message||'Error');}}
    finally{if(alive()&&call===seq){busy=false;sync();}}
  }
  lots.onchange=()=>load(lots.value,0);prev.onclick=()=>load(lots.value,Math.max(0,offset-100));next.onclick=()=>load(lots.value,offset+100);
  select.onclick=()=>{selected=new Set(rows.filter(municipal).map(r=>r.sitio_id));checked.checked=false;sync();};
  all.onclick=()=>{if(!dep.checked)return;selected=new Set(rows.map(r=>r.sitio_id));checked.checked=false;sync();};
  clear.onclick=()=>{selected.clear();checked.checked=false;sync();};
  dep.onchange=()=>{if(!dep.checked)for(const r of rows)if(!municipal(r))selected.delete(r.sitio_id);checked.checked=false;sync();};
  checked.onchange=note.oninput=sync;
  authorize.onclick=async()=>{
    if(authorize.disabled)return;
    const selection=chosen(), nd=selection.filter(r=>!municipal(r)).length;
    if(!window.confirm('¿Autorizar '+selection.length+' copias públicas, '+nd+' solo departamentales? El geoportal no se actualizará automáticamente.'))return;
    busy=true;sync();status.textContent='Registrando autorizaciones…';
    try{
      const {data,error}=await client.rpc('autorizar_lote_etl',{p_departamento:current[0],p_ejecucion:current[1],
        p_seleccion:selection.map(r=>r.contenido),p_justificacion:note.value.trim(),
        p_permitir_departamental:dep.checked});
      if(error)throw error;
      if(alive())await onComplete(data.autorizadas+' copias autorizadas. Descarga el JSON completo antes de publicar.');
    }catch(e){if(alive()){await load(lots.value,offset);status.textContent='Consulta el estado antes de reintentar: '+(e.message||'Error');}}
    finally{if(alive()){busy=false;sync();}}
  };
  void load();
}
