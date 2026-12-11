export function dashboard(root, client, session, role, logout) {
  const el=(tag,value,cls)=>{const n=document.createElement(tag);if(value!==undefined)n.textContent=value;if(cls)n.className=cls;return n;};
  root.innerHTML='<div class="workspace"><aside class="sidebar"><h2>GeoArqueo</h2><p>Arqueología Guatemalteca</p><nav aria-label="Módulos"></nav><button id="logout" class="secondary">Cerrar sesión</button><p id="logout-status" role="status"></p></aside><main class="workbody"><header class="topbar"><span id="account"></span><strong id="role"></strong></header><section id="content"></section></main></div>';
  const content=root.querySelector('#content'),nav=root.querySelector('nav');
  root.querySelector('#account').textContent=session.user.email||'Cuenta autorizada';
  root.querySelector('#role').textContent=role;
  root.querySelector('#logout').onclick=()=>logout(root.querySelector('#logout'),root.querySelector('#logout-status'));
  let version=0;
  const tabs=['Inicio','Sitios arqueológicos','Departamentos','Mis aportes',...(role!=='colaborador'?['Revisión']:[]),'Fuentes',...(role==='administrador'?['Usuarios','Configuración']:[])];
  for(const name of tabs){const b=el('button',name);const icons={'Inicio':'⌂','Sitios arqueológicos':'▤','Departamentos':'◇','Mis aportes':'+','Revisión':'✓','Fuentes':'▧','Usuarios':'♙','Configuración':'⚙'};b.dataset.icon=icons[name];b.onclick=()=>open(name);nav.append(b);}
  async function allSites(){
    const rows=[];const size=100;
    for(let start=0;;start+=size){
      const {data,error}=await client.from('sitios').select('id,nombre,departamento,municipio,region,temporalidad,primer_reporte,hallazgos').order('id').range(start,start+size-1);
      if(error)throw error;
      rows.push(...data);if(data.length<size)return rows;
    }
  }
  async function open(name){
    const v=++version;
    for(const b of nav.children)b.setAttribute('aria-current',b.textContent===name?'page':'false');
    content.replaceChildren(el('h1',name));
    if(!['Inicio','Sitios arqueológicos','Departamentos'].includes(name)){content.append(el('p','Módulo previsto para un próximo hito.','muted'));return;}
    const loading=el('p','Consultando PostgreSQL…','muted');content.append(loading);
    try{
      const rows=await allSites();if(v!==version||!content.isConnected)return;
      loading.remove();
      if(name==='Sitios arqueológicos'){catalog(rows,v);return;}
      const groups=new Map();for(const s of rows){const g=groups.get(s.departamento)||{total:0,known:0};g.total++;if(s.municipio?.trim())g.known++;groups.set(s.departamento,g);}
      if(name==='Inicio'){
        const known=rows.filter(s=>s.municipio?.trim()).length;
        const cards=el('div',undefined,'metrics');
        for(const [label,value] of [['Sitios registrados',rows.length],['Departamentos',groups.size],['Fichas con municipio',known],['Municipio pendiente',rows.length-known]]){const card=el('article',undefined,'metric');card.append(el('strong',String(value)),el('span',label));cards.append(card);}
        content.append(cards);
      }
      const block=el('article',undefined,'surface');block.append(el('h2','Avance territorial'));
      for(const [dept,g] of [...groups].sort((a,b)=>a[0].localeCompare(b[0],'es'))){const line=el('p',dept+' · '+g.total+' fichas · '+g.known+' con municipio');const bar=el('progress');bar.max=g.total;bar.value=g.known;bar.setAttribute('aria-label','Fichas con municipio en '+dept);block.append(line,bar);}
      if(!groups.size)block.append(el('p','No hay fichas disponibles.'));
      content.append(block);
    }catch{if(v===version&&content.isConnected){loading.textContent='No fue posible consultar los datos.';const retry=el('button','Reintentar','secondary');retry.onclick=()=>open(name);content.append(retry);}}
  }
  function catalog(rows,v){
    const controls=el('div',undefined,'filters'),search=el('input'),dept=el('select'),mun=el('select'),period=el('select');
    search.placeholder='Buscar por nombre o ID';search.setAttribute('aria-label','Buscar sitio');
    function options(select,label,values){select.replaceChildren();const first=el('option',label);first.value='';select.append(first);for(const value of [...new Set(values.filter(Boolean))].sort((a,b)=>a.localeCompare(b,'es'))){const o=el('option',value);o.value=value;select.append(o);}select.setAttribute('aria-label',label);}
    options(dept,'Todos los departamentos',rows.map(s=>s.departamento));options(mun,'Todos los municipios',rows.map(s=>s.municipio));options(period,'Todas las temporalidades',rows.map(s=>s.temporalidad));
    const clear=el('button','Limpiar filtros','secondary');clear.onclick=()=>{search.value='';dept.value='';options(mun,'Todos los municipios',rows.map(s=>s.municipio));period.value='';page=0;render();};controls.append(search,dept,mun,period,clear);content.append(controls);
    const count=el('p',undefined,'muted'),list=el('div'),paging=el('div',undefined,'paging');content.append(count,list,paging);let page=0;
    const normalize=s=>String(s??'').normalize('NFD').replace(/[\u0300-\u036f]/g,'').toLowerCase();
    function render(){
      const q=normalize(search.value.trim());const filtered=rows.filter(s=>(!q||normalize(s.nombre+' '+s.id).includes(q))&&(!dept.value||s.departamento===dept.value)&&(!mun.value||s.municipio===mun.value)&&(!period.value||s.temporalidad===period.value)).sort((a,b)=>a.nombre.localeCompare(b.nombre,'es')||a.id.localeCompare(b.id));
      const pages=Math.max(1,Math.ceil(filtered.length/12));page=Math.min(page,pages-1);count.textContent=filtered.length+' de '+rows.length+' fichas';list.replaceChildren();paging.replaceChildren();
      for(const s of filtered.slice(page*12,page*12+12)){
        const detail=el('details',undefined,'site'),summary=el('summary',s.nombre+' · '+(s.municipio||'Municipio pendiente')),body=el('div',undefined,'site-body');if(!s.municipio?.trim())summary.classList.add('municipio-pendiente');detail.append(summary,body);
        for(const [label,value] of [['Identificador',s.id],['Departamento',s.departamento],['Municipio',s.municipio],['Región',s.region],['Temporalidad',s.temporalidad],['Primer reporte',s.primer_reporte],['Hallazgos',s.hallazgos]]){const p=el('p');p.append(el('strong',label+': '),document.createTextNode(value||'Sin información incorporada'));body.append(p);}
        const sources=el('div');body.append(el('h3','Referencias documentales'),sources);let loaded=false,busy=false;
        detail.addEventListener('toggle',async()=>{if(!detail.open||loaded||busy)return;busy=true;sources.textContent='Consultando fuentes…';try{const {data,error}=await client.from('fuentes').select('referencia,pagina').eq('sitio_id',s.id).order('id');if(error)throw error;if(v!==version||!sources.isConnected)return;sources.replaceChildren();for(const f of data)sources.append(el('p',f.referencia+(f.pagina?' · Página '+f.pagina:'')));if(!data.length)sources.textContent='Sin referencias incorporadas.';loaded=true;}catch{sources.textContent='Error al consultar fuentes. Cierra y vuelve a abrir la ficha.';}finally{busy=false;}});
        list.append(detail);
      }
      if(!filtered.length)list.append(el('p','No se encontraron fichas.'));
      const prev=el('button','Anterior','secondary'),next=el('button','Siguiente','secondary');prev.disabled=page===0;next.disabled=page>=pages-1;prev.onclick=()=>{page--;render();};next.onclick=()=>{page++;render();};paging.append(prev,el('span',(page+1)+' / '+pages),next);
    }
    dept.onchange=()=>{options(mun,'Todos los municipios',rows.filter(s=>!dept.value||s.departamento===dept.value).map(s=>s.municipio));page=0;render();};for(const n of [mun,period])n.onchange=()=>{page=0;render();};search.oninput=()=>{page=0;render();};render();
  }
  open('Inicio');
}
