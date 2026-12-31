// ETL-15E: autorización de resúmenes públicos, sin copiar automáticamente el ETL.
const nombres={
 region:'Región',temporalidad:'Temporalidad',primer_reporte:'Primer reporte',
 hallazgos:'Hallazgos arqueológicos',antecedentes:'Antecedentes',historia:'Historia',
 arquitectura:'Arquitectura',distribucion_espacial:'Distribución espacial',
 bibliografia:'Bibliografía',monumentos:'Monumentos',juego_pelota:'Juego de pelota',
 edificios:'Edificios',arte_rupestre:'Arte rupestre',plazas:'Plazas'
};
const estados={documentado:'Documentado',no_identificado:'No identificado en la documentación',
 sin_informacion:'Sin información',destruccion_reportada:'Destrucción reportada'};
// Precarga únicamente textos de una copia pública ligados al mismo aporte vigente.
export function prepararEdicionDocumental(data){
 const campos=data.copia?.campos||{},caracteristicas=data.copia?.caracteristicas||{},origenes=data.origenes_copia||{};
 const seleccion={}, retirados=[];
 for(const c of data.candidatos||[]){
   const anterior=c.clase==='texto'?campos:caracteristicas;
   if(Object.hasOwn(anterior,c.clave)&&origenes[c.clave]===c.aporte_id
      &&(c.clase==='texto'||anterior[c.clave]===c.valor))seleccion[c.clave]=anterior[c.clave];
 }
 for(const k of [...Object.keys(campos),...Object.keys(caracteristicas)])if(!Object.hasOwn(seleccion,k))retirados.push(k);
 return {seleccion,retirados,referencia:data.copia?.referencia||''};
}
export async function mountPublicacionDocumental(root,client,activo){
 const el=(tag,text,cls)=>{const n=document.createElement(tag);if(text!==undefined)n.textContent=text;if(cls)n.className=cls;return n;};
 const boton=(texto,fn)=>{const b=el('button',texto);b.type='button';b.onclick=fn;return b;};
 const label=(texto,n)=>{const l=el('label',texto);l.append(n);return l;};
 const option=(valor,texto)=>{const o=el('option',texto);o.value=valor;return o;};
 const vigente=()=>activo()&&root.isConnected;
 const rpc=async(name,args)=>{const {data,error}=await client.rpc(name,args);if(error)throw error;return data;};
 root.append(el('h2','Autorización documental'),el('p','Selecciona únicamente información ya revisada. Redacta resúmenes públicos con referencias, sin coordenadas, rutas privadas, información sensible ni textos de uso no autorizado. Las fotografías se gestionan aparte.','muted'));
 const dept=el('select'), sitio=el('select'), barra=el('div'), detalle=el('div'), estado=el('p');
 estado.setAttribute('role','status');
 let offset=0,total=0,version=0,ocupado=false;
 const cola=new Map(),panelLote=el('div',undefined,'surface');
 const anterior=boton('Anterior',()=>{offset=Math.max(0,offset-50);cargar();});
 const siguiente=boton('Siguiente',()=>{offset+=50;cargar();});
 const pagina=el('span');
 barra.append(anterior,pagina,siguiente);
 const descargar=boton('Descargar JSON documental autorizado',async()=>{
   descargar.disabled=true;
   try{
     const data=await rpc('exportar_documentacion_autorizada');
     if(!vigente())return;
     const url=URL.createObjectURL(new Blob([JSON.stringify(data,null,2)],{type:'application/json'}));
     const a=el('a');a.href=url;a.download='documentacion-autorizada.json';a.click();
     setTimeout(()=>URL.revokeObjectURL(url),1000);
     estado.textContent='Exportación completa: '+data.length+' fichas. No se publicó en GitHub.';
   }catch(e){estado.textContent=e.message;}finally{descargar.disabled=false;}
 });
 root.append(label('Departamento',dept),barra,label('Ficha arqueológica',sitio),detalle,panelLote,descargar,estado);
 renderCola();
 function renderCola(){
   panelLote.replaceChildren(el('h3','Lote de autorizaciones preparadas'),el('p','Cada ficha debe prepararse y confirmarse individualmente. El lote es temporal y se pierde al salir de Publicaciones. No se publica en el geoportal.','muted'));
   for(const [id,item] of cola){
     const d=el('details');d.append(el('summary',item.nombre+' · '+id));
     const p=el('pre',JSON.stringify({campos:item.decision.campos,caracteristicas:item.decision.caracteristicas,referencia:item.decision.referencia},null,2));
     const quitar=boton('Quitar del lote',()=>{cola.delete(id);renderCola();});quitar.disabled=ocupado;
     d.append(p,quitar);panelLote.append(d);
   }
   panelLote.append(el('p',cola.size+' de 20 fichas preparadas.'));
   const autorizar=boton('Autorizar lote preparado',async()=>{
     if(ocupado||!cola.size||!confirm('Autorizar las '+cola.size+' fichas preparadas? El lote es atómico y reemplaza las copias anteriores.'))return;
     ocupado=true;dept.disabled=true;sitio.disabled=true;anterior.disabled=true;siguiente.disabled=true;
     const id=sitio.value;renderCola();
     try{
       const r=await rpc('autorizar_lote_documental_publico',{p_lote:[...cola.values()].map(x=>x.decision),p_confirmacion:true});
       if(!vigente())return;
       cola.clear();estado.textContent=r.autorizadas+' fichas autorizadas. Aún debes sincronizar el geoportal.';
       await cargar(id);
     }catch(e){if(vigente())estado.textContent=e.message+' El lote no se aplicó. Consulta y vuelve a preparar las fichas desactualizadas.';}
     finally{ocupado=false;if(vigente()){dept.disabled=false;sitio.disabled=false;anterior.disabled=offset===0;siguiente.disabled=offset+50>=total;renderCola();}}
   });
   autorizar.disabled=ocupado||!cola.size;panelLote.append(autorizar);
 }
 dept.onchange=()=>{offset=0;cargar();};
 sitio.onchange=()=>previsualizar();
 async function cargar(conservar=''){
   const token=++version;
   detalle.replaceChildren();sitio.replaceChildren(option('','Seleccionar ficha'));
   anterior.disabled=true;siguiente.disabled=true;dept.disabled=true;sitio.disabled=true;
   try{
     const seleccionado=dept.value;
     const data=await rpc('listar_publicacion_documental',{p_departamento:seleccionado||null,p_desplazamiento:offset});
     if(!vigente()||token!==version)return;
     dept.replaceChildren(option('','Seleccionar departamento'),...data.departamentos.map(d=>option(d,d)));
     dept.value=seleccionado;
     total=data.total;
     pagina.textContent=total?(offset+1)+'–'+Math.min(offset+50,total)+' de '+total:'Sin fichas en la página';
     for(const s of data.sitios) sitio.append(option(s.id,s.nombre+' · '+s.id+(s.autorizado?' · documental autorizada':'')));
     anterior.disabled=offset===0;siguiente.disabled=offset+50>=total;
     if(conservar&&data.sitios.some(s=>s.id===conservar)){sitio.value=conservar;await previsualizar();}
   }catch(e){if(vigente()&&token===version)estado.textContent=e.message;}
   finally{if(vigente()){dept.disabled=ocupado;sitio.disabled=ocupado;}}
 }
 async function previsualizar(){
   const id=sitio.value,token=++version;
   detalle.replaceChildren();
   if(!id)return;
   try{
     const data=await rpc('previsualizar_publicacion_documental',{p_id:id});
     if(!vigente()||token!==version)return;
     detalle.append(el('h3',data.nombre+' · '+data.departamento));
     const edicion=prepararEdicionDocumental(data);
     if(data.copia){
       const previa=el('details');previa.append(el('summary','Copia documental autorizada actualmente'),el('pre',JSON.stringify(data.copia,null,2)));
       detalle.append(previa,el('p','Los textos públicos anteriores con el mismo origen revisado se precargan. Confirma de nuevo los campos, la referencia y la privacidad antes de guardar.','muted'));
       if(edicion.retirados.length)detalle.append(el('p','Campos anteriores no precargados por cambios de origen o elegibilidad: '+edicion.retirados.map(k=>nombres[k]||k).join(', ')+'. Revisa antes de reemplazar la copia.'));
     }
     if(!data.territorio_vigente)detalle.append(el('p','La ficha territorial cambió. Revisa su autorización antes de emitir una copia documental.'));
     const form=el('form'), items=[];
     for(const c of data.candidatos){
       const bloque=el('div',undefined,'surface');
       const check=el('input');check.type='checkbox';check.disabled=!data.territorio_vigente;
       check.checked=!!data.territorio_vigente&&Object.hasOwn(edicion.seleccion,c.clave);
       const titulo=el('label');titulo.append(check,document.createTextNode(' '+(nombres[c.clave]||c.clave)));
       bloque.append(titulo);
       let resumen=null;
       if(c.clase==='texto'){
         const original=el('details');original.append(el('summary','Consultar texto revisado (privado)'),el('p',c.valor));
         resumen=el('textarea');resumen.maxLength=5000;resumen.rows=3;resumen.placeholder='Resumen público redactado y comprobado';
         resumen.value=edicion.seleccion[c.clave]||'';resumen.disabled=!check.checked;resumen.required=check.checked;
         bloque.append(original,label('Texto para publicar',resumen));
         check.onchange=()=>{resumen.disabled=!check.checked;resumen.required=check.checked;};
       }else{
         bloque.append(el('p',estados[c.valor]||c.valor));
       }
       bloque.append(el('p','Fuente de la revisión: '+c.fuente+(c.pagina?' · '+c.pagina:''),'muted'));
       form.append(bloque);items.push({c,check,resumen});
     }
     if(!items.length)form.append(el('p','No hay campos revisados elegibles.'));
     const referencia=el('textarea');referencia.maxLength=1500;referencia.required=true;
     referencia.placeholder='Obra, institución, año, páginas pertinentes…';
     referencia.value=edicion.referencia;
     const nota=el('textarea');nota.maxLength=2000;nota.placeholder='Justificación de autorización o revocación';nota.required=true;
     const confirmacion=el('input');confirmacion.type='checkbox';
     const confirmLabel=el('label');confirmLabel.append(confirmacion,document.createTextNode(' Verifiqué privacidad, derechos, atribución y ausencia de datos de ubicación sensible.'));
     form.append(label('Referencia bibliográfica pública',referencia),label('Justificación',nota),confirmLabel);
     function prepararDecision(){
       if(ocupado||!data.territorio_vigente||!form.reportValidity())return null;
       const campos={},caracteristicas={},origenes={};
       for(const {c,check,resumen} of items)if(check.checked){
         (c.clase==='texto'?campos:caracteristicas)[c.clave]=resumen?resumen.value.trim():c.valor;
         origenes[c.clave]=c.aporte_id;
       }
       if(!Object.keys(origenes).length||!confirmacion.checked){estado.textContent='Selecciona campos y confirma la revisión de privacidad y derechos.';return null;}
       if(typeof data.version_copia!=='string'){estado.textContent='Falta la migración 019. No se puede preparar una edición segura.';return null;}
       return {id,campos,caracteristicas,origenes,referencia:referencia.value.trim(),
         justificacion:nota.value.trim(),version_copia:data.version_copia};
     }
     const guardar=boton(data.copia?'Guardar nueva copia documental':'Autorizar copia documental',async()=>{
       const decision=prepararDecision();if(!decision)return;
       if(!confirm('Autorizar esta copia documental para '+data.nombre+'? Reemplaza cualquier copia documental anterior; no publica el portal.'))return;
       await decidir('autorizar_lote_documental_publico',{p_lote:[decision],p_confirmacion:true},'Copia documental autorizada.');
     });
     const agregar=boton('Preparar ficha para lote',()=>{
       const decision=prepararDecision();if(!decision)return;
       if(cola.size>=20&&!cola.has(id)){estado.textContent='Máximo 20 fichas por lote.';return;}
       if(cola.has(id)&&!confirm('Reemplazar la decisión previamente preparada para esta ficha?'))return;
       cola.set(id,{nombre:data.nombre,decision});renderCola();estado.textContent='Ficha preparada. La autorización aún no se ha registrado.';
     });
     guardar.disabled=!data.territorio_vigente||!items.length;
     agregar.disabled=guardar.disabled;
     const revocar=boton('Revocar solamente la copia documental',async()=>{
       if(ocupado||!nota.value.trim()){estado.textContent='Escribe una justificación de revocación.';return;}
       if(!confirm('Revocar la documentación pública de '+data.nombre+'? Se conserva su autorización territorial.'))return;
       await decidir('revocar_publicacion_documental',{p_id:id,p_justificacion:nota.value.trim()},'Copia documental revocada.');
     });
     revocar.disabled=!data.copia;
     form.append(guardar,agregar,revocar);form.onsubmit=e=>e.preventDefault();detalle.append(form);
     async function decidir(nombre,args,mensaje){
       ocupado=true;guardar.disabled=true;agregar.disabled=true;revocar.disabled=true;dept.disabled=true;sitio.disabled=true;anterior.disabled=true;siguiente.disabled=true;renderCola();
       try{await rpc(nombre,args);if(!vigente())return;cola.delete(id);estado.textContent=mensaje+' Descarga el JSON actualizado antes de publicar.';await cargar(id);}
       catch(e){if(vigente())estado.textContent=e.message;}
       finally{
         ocupado=false;
         if(vigente()){
           dept.disabled=false;sitio.disabled=false;anterior.disabled=offset===0;siguiente.disabled=offset+50>=total;
           if(form.isConnected){guardar.disabled=!data.territorio_vigente||!items.length;agregar.disabled=guardar.disabled;revocar.disabled=!data.copia;}renderCola();
         }
       }
     }
   }catch(e){if(vigente()&&token===version)estado.textContent=e.message;}
 }
 await cargar();
}
