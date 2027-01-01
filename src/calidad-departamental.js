// ETL-16A: diagnóstico departamental de solo lectura.
export async function mountCalidadDepartamental(root,client,activo){
 const el=(tag,text)=>{const n=document.createElement(tag);if(text!==undefined)n.textContent=text;return n;};
 const option=(value,text)=>{const n=el('option',text);n.value=value;return n;};
 const select=el('select'), status=el('p'), resumen=el('div'), alertas=el('div');
 status.setAttribute('role','status');
 const anterior=el('button','Anterior'),siguiente=el('button','Siguiente'),recargar=el('button','Actualizar indicadores');
 anterior.type=siguiente.type=recargar.type='button';
 const label=el('label','Departamento');label.append(select);
 root.append(el('h2','Calidad de información arqueológica'),
   el('p','Diagnóstico de solo lectura. Una coincidencia nominal no implica duplicado. Contrasta fuente e identidad antes de corregir.'),
   label,recargar,resumen,alertas,anterior,siguiente,status);
 let offset=0,total=0,version=0;
 anterior.onclick=()=>{offset=Math.max(0,offset-50);cargar();};
 siguiente.onclick=()=>{offset+=50;cargar();};
 select.onchange=()=>{offset=0;cargar();};
 recargar.onclick=()=>{offset=0;cargar();};
 async function cargar(){
   const token=++version,dept=select.value;
   anterior.disabled=siguiente.disabled=recargar.disabled=select.disabled=true;
   try{
     const {data,error}=await client.rpc('informe_calidad_departamental',{p_departamento:dept||null,p_desplazamiento:offset});
     if(error)throw error;
     if(!activo()||!root.isConnected||token!==version)return;
     select.replaceChildren(option('','Seleccionar departamento'),...data.departamentos.map(d=>option(d.departamento,d.departamento)));
     select.value=dept;
     resumen.replaceChildren();alertas.replaceChildren();
     const grupos=dept?data.departamentos.filter(d=>d.departamento===dept):data.departamentos;
     const table=el('table'),head=el('tr');
     for(const text of ['Departamento','Sitios','Con municipio','Territorial autorizada','Documental autorizada','Por autorizar (con revisión)'])head.append(el('th',text));
     const thead=el('thead'),tbody=el('tbody');thead.append(head);table.append(thead,tbody);
     for(const d of grupos){const tr=el('tr');for(const key of ['departamento','sitios','con_municipio','territoriales_autorizadas','documentales_autorizadas','disponibles_para_autorizar'])tr.append(el('td',String(d[key])));tbody.append(tr);}
     resumen.append(table);
     total=data.total_alertas;
     if(!dept){alertas.append(el('p','Selecciona un departamento para consultar alertas.'));}
     else{
       alertas.append(el('h3','Alertas de calidad · '+total));
       for(const a of data.alertas){
         const d=el('details');d.append(el('summary',a.control+' · '+a.nombre),el('p',a.detalle),el('p','Identificador: '+a.sitio_id));alertas.append(d);
       }
       if(!total)alertas.append(el('p','No hay alertas para los controles actuales.'));
     }
     status.textContent=dept&&total?(offset+1)+'–'+Math.min(offset+50,total)+' de '+total:'Indicadores actualizados.';
     anterior.disabled=offset===0;siguiente.disabled=offset+50>=total;
   }catch(e){if(activo()&&root.isConnected&&token===version)status.textContent=e.message;}
   finally{if(activo()&&root.isConnected&&token===version){recargar.disabled=false;select.disabled=false;}}
 }
 await cargar();
}
