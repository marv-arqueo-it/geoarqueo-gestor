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
 root.append(label('Departamento',dept),barra,label('Ficha arqueológica',sitio),detalle,descargar,estado);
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
     if(data.copia){
       const previa=el('details');previa.append(el('summary','Copia documental autorizada actualmente'),el('pre',JSON.stringify(data.copia,null,2)));
       detalle.append(previa);
     }
     if(!data.territorio_vigente)detalle.append(el('p','La ficha territorial cambió. Revisa su autorización antes de emitir una copia documental.'));
     const form=el('form'), items=[];
     for(const c of data.candidatos){
       const bloque=el('div',undefined,'surface');
       const check=el('input');check.type='checkbox';check.disabled=!data.territorio_vigente;
       const titulo=el('label');titulo.append(check,document.createTextNode(' '+(nombres[c.clave]||c.clave)));
       bloque.append(titulo);
       let resumen=null;
       if(c.clase==='texto'){
         const original=el('details');original.append(el('summary','Consultar texto revisado (privado)'),el('p',c.valor));
         resumen=el('textarea');resumen.maxLength=5000;resumen.rows=3;resumen.placeholder='Resumen público redactado y comprobado';
         resumen.disabled=true;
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
     const nota=el('textarea');nota.maxLength=2000;nota.placeholder='Justificación de autorización o revocación';nota.required=true;
     const confirmacion=el('input');confirmacion.type='checkbox';
     const confirmLabel=el('label');confirmLabel.append(confirmacion,document.createTextNode(' Verifiqué privacidad, derechos, atribución y ausencia de datos de ubicación sensible.'));
     form.append(label('Referencia bibliográfica pública',referencia),label('Justificación',nota),confirmLabel);
     const guardar=boton('Autorizar copia documental',async()=>{
       if(ocupado||!data.territorio_vigente||!form.reportValidity())return;
       const campos={},caracteristicas={},origenes={};
       for(const {c,check,resumen} of items)if(check.checked){
         (c.clase==='texto'?campos:caracteristicas)[c.clave]=resumen?resumen.value.trim():c.valor;
         origenes[c.clave]=c.aporte_id;
       }
       if(!Object.keys(origenes).length||!confirmacion.checked){estado.textContent='Selecciona campos y confirma la revisión de privacidad y derechos.';return;}
       if(!confirm('Autorizar esta copia documental para '+data.nombre+'? Reemplaza cualquier copia documental anterior; no publica el portal.'))return;
       await decidir('autorizar_publicacion_documental',{p_id:id,p_campos:campos,p_caracteristicas:caracteristicas,
         p_origenes:origenes,p_referencia:referencia.value.trim(),p_justificacion:nota.value.trim(),p_confirmacion:true},'Copia documental autorizada.');
     });
     guardar.disabled=!data.territorio_vigente||!items.length;
     const revocar=boton('Revocar solamente la copia documental',async()=>{
       if(ocupado||!nota.value.trim()){estado.textContent='Escribe una justificación de revocación.';return;}
       if(!confirm('Revocar la documentación pública de '+data.nombre+'? Se conserva su autorización territorial.'))return;
       await decidir('revocar_publicacion_documental',{p_id:id,p_justificacion:nota.value.trim()},'Copia documental revocada.');
     });
     revocar.disabled=!data.copia;
     form.append(guardar,revocar);form.onsubmit=e=>e.preventDefault();detalle.append(form);
     async function decidir(nombre,args,mensaje){
       ocupado=true;guardar.disabled=true;revocar.disabled=true;dept.disabled=true;sitio.disabled=true;anterior.disabled=true;siguiente.disabled=true;
       try{await rpc(nombre,args);if(!vigente())return;estado.textContent=mensaje+' Descarga el JSON actualizado antes de publicar.';await cargar(id);}
       catch(e){if(vigente())estado.textContent=e.message;}
       finally{
         ocupado=false;
         if(vigente()){
           dept.disabled=false;sitio.disabled=false;anterior.disabled=offset===0;siguiente.disabled=offset+50>=total;
           if(form.isConnected){guardar.disabled=!data.territorio_vigente||!items.length;revocar.disabled=!data.copia;}
         }
       }
     }
   }catch(e){if(vigente()&&token===version)estado.textContent=e.message;}
 }
 await cargar();
}
