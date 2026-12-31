import { mountRevisionETL } from './revision-etl.js';
import { mountPublicacionETL } from './publicacion-etl.js';
import { mountPublicacionDocumental } from './publicacion-documental.js';
import { mountCalidadDepartamental } from './calidad-departamental.js';

export function dashboard(root, client, session, role, logout) {
  const el=(tag,value,cls)=>{const n=document.createElement(tag);if(value!==undefined)n.textContent=value;if(cls)n.className=cls;return n;};
  root.innerHTML='<div class="workspace"><aside class="sidebar"><h2>GeoArqueo</h2><p>Arqueología Guatemalteca</p><nav aria-label="Módulos"></nav><button id="logout" class="secondary">Cerrar sesión</button><p id="logout-status" role="status"></p></aside><main class="workbody"><header class="topbar"><span id="account"></span><strong id="role"></strong></header><section id="content"></section></main></div>';
  const content=root.querySelector('#content'),nav=root.querySelector('nav');
  root.querySelector('#account').textContent=session.user.email||'Cuenta autorizada';
  root.querySelector('#role').textContent=role;
  root.querySelector('#logout').onclick=()=>logout(root.querySelector('#logout'),root.querySelector('#logout-status'));
  let version=0, revisionFeedback='', publicacionFeedback='';
  const tabs=['Inicio','Sitios arqueológicos','Departamentos','Nuevo sitio','Documentación','Archivo fotográfico','Mis aportes',...(role!=='colaborador'?['Revisión']:[]),'Fuentes',...(role==='administrador'?['Publicaciones','Usuarios','Configuración']:[])];
  for(const name of tabs){const b=el('button',name);const icons={'Inicio':'⌂','Sitios arqueológicos':'▤','Departamentos':'◇','Archivo fotográfico':'▣','Documentación':'▧','Nuevo sitio':'⊕','Mis aportes':'+','Revisión':'✓','Fuentes':'▧','Publicaciones':'⇧','Usuarios':'♙','Configuración':'⚙'};b.dataset.icon=icons[name];b.onclick=()=>open(name);nav.append(b);}
  async function territory(){
    const [d,m]=await Promise.all([client.from('cat_departamentos').select('codigo,nombre').order('nombre'),client.from('cat_municipios').select('codigo,departamento,nombre').order('nombre')]);
    if(d.error||m.error)throw d.error||m.error;return {d:d.data,m:m.data};
  }
  function fill(s,placeholder,values){s.replaceChildren();for(const t of ['',...values]){const o=el('option',t||placeholder);o.value=t;s.append(o);}}
  function pair(t,d,m){fill(d,'Seleccionar departamento',t.d.map(x=>x.nombre));const refresh=()=>fill(m,'Municipio pendiente',t.m.filter(x=>x.departamento===t.d.find(y=>y.nombre===d.value)?.codigo).map(x=>x.nombre));d.onchange=refresh;refresh();return refresh;}
  function siteFilters(t,rows,site,form,changed=()=>{}){
    const d=el('select'),m=el('select');const refreshM=pair(t,d,m);d.options[0].textContent='Todos los departamentos';
    const refresh=()=>{site.replaceChildren();const o=el('option','Seleccionar sitio');o.value='';site.append(o);for(const s of rows.filter(s=>(!d.value||s.departamento===d.value)&&(!m.value||s.municipio===m.value)).sort((a,b)=>a.nombre.localeCompare(b.nombre,'es'))){const o=el('option',s.nombre+' · '+s.departamento+' · '+s.id);o.value=s.id;site.append(o);}changed();};
    d.onchange=()=>{refreshM();m.options[0].textContent='Todos los municipios';refresh();};m.onchange=refresh;m.options[0].textContent='Todos los municipios';
    for(const [name,n] of [['Filtrar por departamento',d],['Filtrar por municipio',m]]){const l=el('label',name);l.append(n);form.append(l);}refresh();
  }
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
    if(name==='Revisión'&&role!=='colaborador'){await review(v);return;}
    if(name==='Publicaciones'&&role==='administrador'){await publications(v);return;}
    if(name==='Archivo fotográfico'){await photos(v);return;}
    if(name==='Documentación'){await documentation(v);return;}
    if(name==='Nuevo sitio'){await newSite(v);return;}
    if(name==='Mis aportes'){await contributions(v);return;}
    if(!['Inicio','Sitios arqueológicos','Departamentos'].includes(name)){content.append(el('p','Módulo previsto para un próximo hito.','muted'));return;}
    const loading=el('p','Consultando PostgreSQL…','muted');content.append(loading);
    try{
      const [rows,t]=await Promise.all([allSites(),territory()]);if(v!==version||!content.isConnected)return;
      loading.remove();
      if(name==='Sitios arqueológicos'){catalog(rows,v,t);return;}
      const groups=new Map(t.d.map(d=>[d.nombre,{total:0,known:0}]));for(const s of rows){const g=groups.get(s.departamento)||{total:0,known:0};g.total++;if(s.municipio?.trim())g.known++;groups.set(s.departamento,g);}
      if(name==='Inicio'){
        const known=rows.filter(s=>s.municipio?.trim()).length;
        const cards=el('div',undefined,'metrics');
        for(const [label,value] of [['Sitios registrados',rows.length],['Departamentos incorporados',[...groups.values()].filter(g=>g.total>0).length],['Fichas con municipio',known],['Municipio pendiente',rows.length-known]]){const card=el('article',undefined,'metric');card.append(el('strong',String(value)),el('span',label));cards.append(card);}
        content.append(cards);
      }
      const block=el('article',undefined,'surface');block.append(el('h2','Avance territorial'));
      for(const [dept,g] of [...groups].sort((a,b)=>a[0].localeCompare(b[0],'es'))){const line=el('p',dept+' · '+g.total+' fichas · '+g.known+' con municipio');const bar=el('progress');bar.max=g.total||1;bar.value=g.known;bar.setAttribute('aria-label','Fichas con municipio en '+dept);block.append(line,bar);}
      if(!groups.size)block.append(el('p','No hay fichas disponibles.'));
      content.append(block);
    }catch{if(v===version&&content.isConnected){loading.textContent='No fue posible consultar los datos.';const retry=el('button','Reintentar','secondary');retry.onclick=()=>open(name);content.append(retry);}}
  }
  async function publications(v){
    if(publicacionFeedback){const feedback=el('p',publicacionFeedback,'surface');feedback.setAttribute('role','status');content.append(feedback);publicacionFeedback='';}
    const etl=el('article',undefined,'surface');content.append(etl);
    mountPublicacionETL(etl,client,()=>v===version,async message=>{publicacionFeedback=message;await open('Publicaciones');});
    const documental=el('article',undefined,'surface');content.append(documental);
    mountPublicacionDocumental(documental,client,()=>v===version);
    const calidad=el('article',undefined,'surface');content.append(calidad);
    mountCalidadDepartamental(calidad,client,()=>v===version);
    const panel=el('article',undefined,'surface');content.append(panel);panel.append(el('h2','Publicaciones autorizadas'),el('p','Revisar nombre y ubicación municipal antes de autorizar. No incluye imágenes ni coordenadas.','muted'));
    try{const [rows,t]=await Promise.all([allSites(),territory()]);if(v!==version||!panel.isConnected)return;
    const form=el('form'),site=el('select'),note=el('textarea'),preview=el('pre'),status=el('p');siteFilters(t,rows,site,form,()=>{preview.textContent='';});site.required=true;note.required=true;note.maxLength=2000;note.placeholder='Justificación de la decisión';const l=el('label','Sitio');l.append(site);form.append(l,preview,note);
    site.onchange=()=>{const s=rows.find(x=>x.id===site.value);preview.textContent=s?JSON.stringify({id:s.id,nombre:s.nombre,departamento:s.departamento,municipio:s.municipio,precision_geografica:s.municipio?'municipal':'departamental',geometry:null},null,2):'';};
    const buttons=[];for(const [title,rpc] of [['Autorizar copia pública','autorizar_publicacion_sitio'],['Revocar autorización','revocar_publicacion_sitio']]){const b=el('button',title);b.type='button';buttons.push(b);b.onclick=async()=>{if(!form.reportValidity()||!confirm(title+' — '+site.options[site.selectedIndex].textContent+(rpc==='autorizar_publicacion_sitio'&&!rows.find(x=>x.id===site.value)?.municipio?' (solo territorio departamental)':'')))return;buttons.forEach(x=>x.disabled=true);try{const {error}=await client.rpc(rpc,{p_id:site.value,p_justificacion:note.value});if(error)throw error;status.textContent='Decisión registrada. La web pública no se modifica automáticamente.';await load();}catch(e){status.textContent=e.message;}finally{buttons.forEach(x=>x.disabled=false);}};form.append(b);}
    form.append(status);panel.append(form);const list=el('div');panel.append(list);
    async function load(){const {data,error}=await client.from('publicaciones_sitios').select('sitio_id,contenido,autorizado_en').order('sitio_id').limit(100);if(v!==version)return;list.replaceChildren(el('h3','Autorizaciones recientes (máximo 100)'));if(error){list.append(el('p',error.message));return;}for(const a of data)list.append(el('p',a.contenido.nombre+' · '+a.contenido.departamento+' · '+a.autorizado_en));}
    const exportBtn=el('button','Descargar JSON autorizado');exportBtn.onclick=async()=>{exportBtn.disabled=true;try{const {data,error}=await client.rpc('exportar_sitios_autorizados');if(error)throw error;const url=URL.createObjectURL(new Blob([JSON.stringify(data,null,2)],{type:'application/json'}));const a=el('a');a.href=url;a.download='sitios-autorizados.json';a.click();setTimeout(()=>URL.revokeObjectURL(url),1000);status.textContent='Exportación generada. Revisar antes de publicar.';}catch(e){status.textContent=e.message;}finally{exportBtn.disabled=false;}};panel.append(exportBtn);await load();
    }catch(e){panel.append(el('p',e.message));}
  }
  async function photos(v){
    const panel=el('article',undefined,'surface');content.append(panel);panel.append(el('h2','Archivo fotográfico privado'),el('p','La aprobación documental no autoriza publicación.','muted'));
    try{
      const [rows,t]=await Promise.all([allSites(),territory()]);if(v!==version||!panel.isConnected)return;
      const form=el('form'),site=el('select'),status=el('p'),fields={};
      siteFilters(t,rows,site,form);site.required=true;
      const label=(title,n)=>{const l=el('label',title);l.append(n);form.append(l);};
      label('Sitio arqueológico',site);
      for(const [key,title,tag,required,max] of [['titulo','Título','input',true,250],['descripcion','Descripción','textarea',true,4000],['autor','Autor original (o desconocido)','input',true,250],['titular','Titular de derechos (o desconocido)','input',true,250],['fuente','Fuente documental','textarea',true,2000],['credito','Crédito de publicación','input',false,500],['evidencia','Evidencia de autorización','textarea',false,4000],['fecha','Fecha de captura','input',false,0]]){const n=el(tag);n.required=required;if(max)n.maxLength=max;fields[key]=n;label(title,n);}
      fields.fecha.type='date';const tipo=el('select'),licencia=el('select'),file=el('input');
      fill(tipo,'Seleccionar tipo',['fotografia','plano','croquis','mapa','ilustracion']);fill(licencia,'Seleccionar licencia',['pendiente','derechos_reservados','permiso_expreso','CC BY 4.0','CC BY-SA 4.0','CC0','dominio_publico']);tipo.required=licencia.required=true;licencia.value='pendiente';
      file.type='file';file.accept='image/jpeg,image/png,image/webp';file.required=true;label('Tipo',tipo);label('Licencia',licencia);label('Original privado (JPG, PNG, WebP; máximo 5 MiB)',file);
      const submit=el('button','Registrar archivo para revisión');submit.type='submit';status.setAttribute('role','status');form.append(submit,status);panel.append(form);
      const list=el('article',undefined,'surface');content.append(list);
      async function load(){
        const {data,error}=await client.from('archivos').select('*').order('creado_en',{ascending:false}).limit(100);if(v!==version||!list.isConnected)return;
        list.replaceChildren(el('h2',role==='colaborador'?'Mis archivos':'Archivo y revisión'));
        if(error){list.append(el('p',error.message));return;}
        for(const a of data){const d=el('details',undefined,'site'),b=el('div',undefined,'site-body');d.append(el('summary',a.titulo+' · '+a.estado),b);for(const k of ['sitio_id','descripcion','tipo','autor','titular','fuente','licencia','credito','evidencia_autorizacion','fecha_captura','colaborador','observacion'])b.append(el('p',k+': '+(a[k]??'Sin información')));
          const preview=el('button','Ver original privado','secondary');preview.type='button';preview.onclick=async()=>{const {data,error}=await client.storage.from('aportes-privados').createSignedUrl(a.ruta,60);if(error){b.append(el('p',error.message));return;}const img=el('img');img.alt=a.titulo;img.style.maxWidth='100%';img.referrerPolicy='no-referrer';img.src=data.signedUrl;b.append(img);};b.append(preview);
          if(role!=='colaborador'&&a.colaborador!==session.user.id&&a.estado==='pendiente'){const note=el('textarea'),msg=el('p');note.placeholder='Justificación obligatoria';b.append(note);const buttons=[];for(const decision of ['aprobado','rechazado']){const btn=el('button',decision==='aprobado'?'Aprobar archivo':'Rechazar archivo');buttons.push(btn);btn.onclick=async()=>{if(!note.value.trim()||!confirm('Confirmar '+decision+' (sin publicar)'))return;buttons.forEach(x=>x.disabled=true);try{const {error}=await client.rpc('revisar_archivo',{p_id:a.id,p_decision:decision,p_observacion:note.value});if(error)throw error;await load();}catch(e){msg.textContent=e.message;buttons.forEach(x=>x.disabled=false);}};b.append(btn);}b.append(msg);}list.append(d);}
      }
      form.onsubmit=async e=>{e.preventDefault();if(submit.disabled)return;const f=file.files[0],ext={'image/jpeg':'jpg','image/png':'png','image/webp':'webp'}[f?.type];if(!ext||!f.size||f.size>5242880){status.textContent='Archivo inválido o superior a 5 MiB.';return;}submit.disabled=true;let uploaded=false,registered=false;const ruta=session.user.id+'/'+crypto.randomUUID()+'.'+ext;
        try{status.textContent='Subiendo original privado…';const up=await client.storage.from('aportes-privados').upload(ruta,f,{upsert:false,contentType:f.type});if(up.error)throw up.error;uploaded=true;const p={p_sitio:site.value,p_ruta:ruta,p_tipo:tipo.value,p_licencia:licencia.value};for(const [k,n] of Object.entries(fields))p['p_'+k]=n.value||null;const {error}=await client.rpc('registrar_archivo',p);if(error)throw error;registered=true;form.reset();status.textContent='Archivo registrado como pendiente.';await load();}catch(e){status.textContent='Error: '+e.message;if(uploaded&&!registered){const cleanup=await client.storage.from('aportes-privados').remove([ruta]);if(cleanup.error)status.textContent+=' · Revisar archivo sin registrar: '+ruta;}}finally{submit.disabled=false;}};
      await load();
    }catch(e){panel.append(el('p','No se pudo cargar el archivo fotográfico: '+e.message));}
  }
  async function documentation(v){
    const panel=el('article',undefined,'surface');content.append(panel);panel.append(el('h2','Características y fuentes documentales'));
    try{
      const [rows,t]=await Promise.all([allSites(),territory()]);if(v!==version||!panel.isConnected)return;
      const form=el('form'),site=el('select'),kind=el('select'),type=el('select'),state=el('select'),evidence=el('textarea'),source=el('textarea'),page=el('input'),status=el('p');
      const options=(s,entries)=>{for(const [k,t] of entries){const o=el('option',t);o.value=k;s.append(o);}};
      options(site,[['','Seleccionar sitio'],...rows.sort((a,b)=>a.nombre.localeCompare(b.nombre,'es')).map(s=>[s.id,s.nombre+' · '+s.departamento])]);
      options(kind,[['caracteristica','Característica arqueológica'],['fuente','Fuente adicional']]);
      options(type,[['monumentos','Monumentos'],['juego_pelota','Juego de pelota'],['edificios','Edificios'],['arte_rupestre','Arte rupestre'],['plazas','Plazas']]);
      options(state,[['documentado','Documentado'],['no_identificado','No identificado'],['sin_informacion','Sin información'],['destruccion_reportada','Destrucción reportada'],['revision_requerida','Revisión requerida']]);
      const label=(t,n)=>{const l=el('label',t);l.append(n);form.append(l);return l;};
      siteFilters(t,rows,site,form);label('Sitio',site);label('Tipo de aporte',kind);const extra=[label('Característica',type),label('Estado',state),label('Evidencia',evidence)];label('Fuente documental',source);label('Página (opcional)',page);
      site.required=source.required=true;source.maxLength=2000;evidence.maxLength=10000;page.maxLength=100;
      const refresh=()=>{const show=kind.value==='caracteristica';for(const l of extra)l.style.display=show?'':'none';evidence.required=show;};kind.onchange=refresh;refresh();
      const submit=el('button','Enviar para revisión');submit.type='submit';status.setAttribute('role','status');form.append(submit,status);panel.append(form);
      form.onsubmit=async e=>{e.preventDefault();if(submit.disabled)return;submit.disabled=true;try{const car=kind.value==='caracteristica';const {error}=await client.rpc('proponer_documentacion',{p_sitio:site.value,p_campo:kind.value,p_tipo:car?type.value:null,p_estado:car?state.value:null,p_evidencia:car?evidence.value:null,p_fuente:source.value,p_pagina:page.value||null});if(error)throw error;status.textContent='Propuesta pendiente registrada.';source.value=evidence.value=page.value='';}catch(e){status.textContent='No se pudo registrar: '+e.message;}finally{submit.disabled=false;}};
    }catch{panel.append(el('p','No fue posible cargar el formulario.'));}
  }
  async function newSite(v){
    const panel=el('article',undefined,'surface'),form=el('form');content.append(panel);
    panel.append(el('h2','Proponer nuevo sitio arqueológico'),el('p','La incorporación requiere revisión independiente.','muted'),form);
    const name=el('input'),dept=el('select'),mun=el('select'),source=el('textarea'),page=el('input'),status=el('p');
    let t;try{t=await territory();}catch{panel.append(el('p','No se pudo cargar el catálogo territorial.'));return;}if(v!==version||!panel.isConnected)return;const refreshMunicipios=pair(t,dept,mun);
    name.required=dept.required=source.required=true;name.maxLength=250;mun.maxLength=150;source.maxLength=2000;page.maxLength=100;source.rows=4;
    for(const [t,n] of [['Nombre del sitio',name],['Departamento',dept],['Municipio (opcional)',mun],['Fuente documental',source],['Página (opcional)',page]]){const l=el('label',t);l.append(n);form.append(l);}
    const submit=el('button','Enviar propuesta de nuevo sitio');submit.type='submit';status.setAttribute('role','status');form.append(submit,status);
    form.onsubmit=async e=>{e.preventDefault();if(submit.disabled)return;submit.disabled=true;status.textContent='Enviando…';try{const {error}=await client.rpc('proponer_sitio',{p_nombre:name.value,p_departamento:dept.value,p_municipio:mun.value||null,p_fuente:source.value,p_pagina:page.value||null});if(error)throw error;if(v===version&&panel.isConnected){form.reset();refreshMunicipios();status.textContent='Propuesta pendiente registrada. Consulta Mis aportes.';}}catch(e){status.textContent='No se pudo registrar: '+(e.message||'Error');}finally{submit.disabled=false;}};
  }
  async function review(v){
    if(revisionFeedback){const feedback=el('p',revisionFeedback,'surface');feedback.setAttribute('role','status');content.append(feedback);revisionFeedback='';}
    const etlPanel=el('article',undefined,'surface');content.append(etlPanel);
    mountRevisionETL(etlPanel,client,()=>v===version,async message=>{revisionFeedback=message;await open('Revisión');});
    if(role==='administrador'){
      const prepare=el('article',undefined,'surface');content.append(prepare);
      mountRevisionETL(prepare,client,()=>v===version,async message=>{revisionFeedback=message;await open('Revisión');},'proponer');
    }
    const territorial=el('article',undefined,'surface');content.append(territorial);
    mountRevisionETL(territorial,client,()=>v===version,async message=>{revisionFeedback=message;await open('Revisión');},'revisar');
    if(role==='administrador'){
      const documentalPrep=el('article',undefined,'surface');content.append(documentalPrep);
      mountRevisionETL(documentalPrep,client,()=>v===version,async message=>{revisionFeedback=message;await open('Revisión');},'documental-proponer');
    }
    const documentalRev=el('article',undefined,'surface');content.append(documentalRev);
    mountRevisionETL(documentalRev,client,()=>v===version,async message=>{revisionFeedback=message;await open('Revisión');},'documental-revisar');
    const panel=el('article',undefined,'surface');content.append(panel);
    panel.append(el('h2','Bandeja de revisión'),el('p','Decisión interna; no autoriza publicación.','muted'));
    const status=el('p','Consultando…');status.setAttribute('role','status');panel.append(status);
    try{
      const {data,error}=await client.from('aportes').select('id,sitio_id,autor,campo,valor,fuente,pagina,estado,creado_en,observacion').order('creado_en',{ascending:false}).limit(100);
      if(error)throw error;if(v!==version||!panel.isConnected)return;
      const sites=await allSites();if(v!==version||!panel.isConnected)return;
      status.textContent=data.length+' aportes recientes (máximo 100)';
      for(const a of data){
        const site=sites.find(s=>s.id===a.sitio_id),d=el('details',undefined,'site'),body=el('div',undefined,'site-body');
        d.append(el('summary',(site?.nombre||a.sitio_id||a.valor?.nombre||'Nuevo sitio')+' · '+a.campo+' · '+a.estado),body);
        for(const [k,val] of [['Autor',a.autor],['Fecha',a.creado_en],['Valor al proponer',a.campo==='departamento'?JSON.stringify(a.valor?.base):a.valor?.base],['Valor vigente',a.campo==='departamento'?[site?.departamento,site?.municipio].filter(Boolean).join(' · '):site?.[a.campo]],['Detalle documental',['fuente','caracteristica'].includes(a.campo)?JSON.stringify(a.valor):null],['Propuesta',['nuevo_sitio','departamento'].includes(a.campo)?[a.valor?.nombre,a.valor?.departamento,a.valor?.municipio].filter(Boolean).join(' · '):a.valor?.valor],['Fuente',a.fuente],['Página',a.pagina],['Observación',a.observacion]]){const p=el('p');p.append(el('strong',k+': '),document.createTextNode(val==null?'Sin información':String(val)));body.append(p);}
        if(a.estado==='pendiente'&&a.autor!==session.user.id){
          const form=el('form'),label=el('label','Justificación obligatoria'),note=el('textarea'),msg=el('p');note.required=true;note.maxLength=2000;label.append(note);form.append(label);
          const reject=el('button','Rechazar aporte','secondary'),approve=el('button','Aprobar aporte','primary');reject.type=approve.type='button';msg.setAttribute('role','status');
          const decide=async decision=>{if(!form.reportValidity()||!note.value.trim())return;if(!confirm('¿Confirmar decisión: '+decision+'?'))return;reject.disabled=approve.disabled=true;try{const {error}=await client.rpc('revisar_aporte',{p_id:a.id,p_decision:decision,p_observacion:note.value});if(error)throw error;if(v===version&&panel.isConnected)await open('Revisión');}catch(e){msg.textContent='No se pudo registrar la decisión: '+(e.message||'Error');reject.disabled=approve.disabled=false;}};
          reject.onclick=()=>decide('rechazado');approve.onclick=()=>decide('aprobado');form.onsubmit=e=>e.preventDefault();form.append(reject,approve,msg);body.append(form);
        }else if(a.estado==='pendiente')body.append(el('p','No puedes revisar tu propio aporte.','muted'));
        panel.append(d);
      }
      if(!data.length)panel.append(el('p','No hay aportes.'));
    }catch{status.textContent='No fue posible cargar la bandeja.';}
  }
  async function contributions(v){
    const panel=el('article',undefined,'surface');content.append(panel);
    panel.append(el('h2','Nuevo aporte'),el('p','La propuesta no modifica la ficha original.','muted'));
    try{
      const [rows,t]=await Promise.all([allSites(),territory()]);if(v!==version||!panel.isConnected)return;
      const form=el('form'),site=el('select'),field=el('select'),value=el('textarea'),source=el('textarea'),page=el('input'),status=el('p'),base=el('p');
      const fields={nombre:'Nombre',departamento:'Departamento y municipio',municipio:'Municipio',region:'Región',temporalidad:'Temporalidad',primer_reporte:'Primer reporte',hallazgos:'Hallazgos'};
      function option(s,k,t){const o=el('option',t);o.value=k;s.append(o);}
      option(site,'','Seleccionar sitio');for(const s of rows.sort((a,b)=>a.nombre.localeCompare(b.nombre,'es')))option(site,s.id,s.nombre+' · '+s.departamento+' · '+s.id);
      for(const [k,t] of Object.entries(fields))option(field,k,t);
      function label(t,n){const l=el('label',t);l.append(n);form.append(l);}
      site.required=true;value.required=true;value.maxLength=10000;source.required=true;source.maxLength=2000;page.maxLength=100;value.rows=5;source.rows=3;
      siteFilters(t,rows,site,form);label('Sitio arqueológico',site);label('Campo',field);form.append(base);label('Información propuesta',value);const td=el('select'),tm=el('select');const refreshM=pair(t,td,tm);label('Departamento propuesto',td);label('Municipio propuesto',tm);label('Fuente documental',source);label('Página (opcional)',page);
      const refreshBase=()=>{const s=rows.find(s=>s.id===site.value),geo=['departamento','municipio'].includes(field.value);base.textContent='Valor vigente: '+(geo?[s?.departamento,s?.municipio].filter(Boolean).join(' · '):s?.[field.value]||'Sin información');value.parentElement.style.display=geo?'none':'';value.required=!geo;td.parentElement.style.display=geo?'':'none';tm.parentElement.style.display=geo?'':'none';td.required=geo;td.disabled=field.value==='municipio';td.value=s?.departamento||'';refreshM();tm.value=s?.municipio||'';};site.onchange=field.onchange=refreshBase;refreshBase();
      const submit=el('button','Enviar aporte para revisión');submit.type='submit';status.setAttribute('role','status');form.append(submit,status);panel.append(form);
      const history=el('article',undefined,'surface');content.append(history);
      async function loadHistory(){
        history.replaceChildren(el('h2','Mis aportes'));
        const {data,error}=await client.from('aportes').select('id,sitio_id,campo,valor,fuente,pagina,estado,creado_en').eq('autor',session.user.id).order('creado_en',{ascending:false}).limit(100);
        if(v!==version||!history.isConnected)return;
        if(error){history.append(el('p','No fue posible consultar los aportes.'));return;}
        if(!data.length)history.append(el('p','Todavía no hay aportes.'));
        for(const a of data){const d=el('details',undefined,'site');d.append(el('summary',(rows.find(s=>s.id===a.sitio_id)?.nombre||a.sitio_id||a.valor?.nombre||'Nuevo sitio')+' · '+(fields[a.campo]||a.campo)+' · '+a.estado),el('p',String(['nuevo_sitio','departamento'].includes(a.campo)?[a.valor?.nombre,a.valor?.departamento,a.valor?.municipio].filter(Boolean).join(' · '):a.valor?.valor??JSON.stringify(a.valor))),el('p',a.fuente),el('p',a.creado_en));history.append(d);}
      }
      form.onsubmit=async e=>{e.preventDefault();if(submit.disabled)return;submit.disabled=true;status.textContent='Enviando…';try{
        const geo=['departamento','municipio'].includes(field.value);const {error}=geo?await client.rpc('proponer_territorio',{p_sitio:site.value,p_departamento:td.value,p_municipio:tm.value||null,p_fuente:source.value,p_pagina:page.value||null}):await client.rpc('crear_aporte',{p_sitio:site.value,p_campo:field.value,p_valor:value.value,p_fuente:source.value,p_pagina:page.value||null});
        if(error)throw error;status.textContent='Aporte registrado como pendiente.';value.value=source.value=page.value='';await loadHistory();
      }catch{status.textContent='No se pudo registrar el aporte. Verifica los datos y la migración del servidor.';}finally{submit.disabled=false;}};
      await loadHistory();
    }catch{panel.append(el('p','No fue posible cargar el formulario.'));}
  }
  function catalog(rows,v){
    const controls=el('div',undefined,'filters'),search=el('input'),dept=el('select'),mun=el('select'),period=el('select');
    search.placeholder='Buscar por nombre o ID';search.setAttribute('aria-label','Buscar sitio');
    function options(select,label,values){select.replaceChildren();const first=el('option',label);first.value='';select.append(first);for(const value of [...new Set(values.filter(Boolean))].sort((a,b)=>a.localeCompare(b,'es'))){const o=el('option',value);o.value=value;select.append(o);}select.setAttribute('aria-label',label);}
    options(dept,'Todos los departamentos',t.d.map(d=>d.nombre));options(mun,'Todos los municipios',rows.map(s=>s.municipio));options(period,'Todas las temporalidades',rows.map(s=>s.temporalidad));
    const clear=el('button','Limpiar filtros','secondary');clear.onclick=()=>{search.value='';dept.value='';options(mun,'Todos los municipios',rows.map(s=>s.municipio));period.value='';page=0;render();};controls.append(search,dept,mun,period,clear);content.append(controls);
    const count=el('p',undefined,'muted'),list=el('div'),paging=el('div',undefined,'paging');content.append(count,list,paging);let page=0;
    const normalize=s=>String(s??'').normalize('NFD').replace(/[\u0300-\u036f]/g,'').toLowerCase();
    function render(){
      const q=normalize(search.value.trim());const filtered=rows.filter(s=>(!q||normalize(s.nombre+' '+s.id).includes(q))&&(!dept.value||s.departamento===dept.value)&&(!mun.value||s.municipio===mun.value)&&(!period.value||s.temporalidad===period.value)).sort((a,b)=>a.nombre.localeCompare(b.nombre,'es')||a.id.localeCompare(b.id));
      const pages=Math.max(1,Math.ceil(filtered.length/12));page=Math.min(page,pages-1);count.textContent=filtered.length+' de '+rows.length+' fichas';list.replaceChildren();paging.replaceChildren();
      for(const s of filtered.slice(page*12,page*12+12)){
        const detail=el('details',undefined,'site'),summary=el('summary',s.nombre+' · '+(s.municipio||'Municipio pendiente')),body=el('div',undefined,'site-body');if(!s.municipio?.trim())summary.classList.add('municipio-pendiente');detail.append(summary,body);
        for(const [label,value] of [['Identificador',s.id],['Departamento',s.departamento],['Municipio',s.municipio],['Región',s.region],['Temporalidad',s.temporalidad],['Primer reporte',s.primer_reporte],['Hallazgos',s.hallazgos]]){const p=el('p');p.append(el('strong',label+': '),document.createTextNode(value||'Sin información incorporada'));body.append(p);}
        const docs=el('div'),chars=el('div'),sources=el('div');
        body.append(el('h3','Contenido documental revisado'),docs,el('h3','Características arqueológicas revisadas'),chars,el('h3','Referencias documentales'),sources);
        let loaded=false,busy=false;
        detail.addEventListener('toggle',async()=>{
          if(!detail.open||loaded||busy)return;busy=true;
          for(const e of [docs,chars,sources])e.textContent='Consultando…';
          try{
            const [a,b,c]=await Promise.all([
              client.from('sitios').select('antecedentes,historia,arquitectura,distribucion_espacial,bibliografia').eq('id',s.id).single(),
              client.from('sitios_caracteristicas').select('tipo,estado,evidencia').eq('sitio_id',s.id).order('tipo'),
              client.from('fuentes').select('referencia,pagina').eq('sitio_id',s.id).order('id')
            ]);
            if(v!==version||!sources.isConnected)return;
            docs.replaceChildren();chars.replaceChildren();sources.replaceChildren();
            if(a.error)docs.textContent='No se pudo consultar el contenido documental.';
            else for(const [label,k] of [['Antecedentes','antecedentes'],['Historia','historia'],['Arquitectura','arquitectura'],['Distribución espacial','distribucion_espacial'],['Bibliografía','bibliografia']]){
              const p=el('p');p.append(el('strong',label+': '),document.createTextNode(a.data[k]||'Sin información incorporada'));p.style.whiteSpace='pre-wrap';p.style.overflowWrap='anywhere';docs.append(p);
            }
            if(b.error)chars.textContent='No se pudieron consultar características.';
            else if(!b.data.length)chars.textContent='Sin características incorporadas.';
            else for(const c of b.data){const p=el('p');p.append(el('strong',c.tipo+' · '+c.estado+': '),document.createTextNode(c.evidencia||'Sin evidencia'));chars.append(p);}
            if(c.error)sources.textContent='No se pudieron consultar fuentes.';
            else if(!c.data.length)sources.textContent='Sin referencias incorporadas.';
            else for(const f of c.data)sources.append(el('p',f.referencia+(f.pagina?' · Página '+f.pagina:'')));
            loaded=!a.error&&!b.error&&!c.error;
          }catch{for(const e of [docs,chars,sources])e.textContent='Error al consultar. Cierra y vuelve a abrir la ficha.';}
          finally{busy=false;}
        });
        list.append(detail);
      }
      if(!filtered.length)list.append(el('p','No se encontraron fichas.'));
      const prev=el('button','Anterior','secondary'),next=el('button','Siguiente','secondary');prev.disabled=page===0;next.disabled=page>=pages-1;prev.onclick=()=>{page--;render();};next.onclick=()=>{page++;render();};paging.append(prev,el('span',(page+1)+' / '+pages),next);
    }
    dept.onchange=()=>{options(mun,'Todos los municipios',rows.filter(s=>!dept.value||s.departamento===dept.value).map(s=>s.municipio));page=0;render();};for(const n of [mun,period])n.onchange=()=>{page=0;render();};search.oninput=()=>{page=0;render();};render();
  }
  open('Inicio');
}
