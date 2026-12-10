import './styles/main.css';
import { dashboard } from './dashboard.js';
import { supabase } from './services/client.js';
const root = document.querySelector('#app');
const roles = new Set(['administrador','revisor','colaborador']);
let revision = 0;
function login(message = '') {
  root.innerHTML = `<div class="login"><aside class="brand"><span class="eyebrow">Arqueología Guatemalteca</span><h1>Investigar, documentar y proteger.</h1><p>Una plataforma colaborativa para preservar el patrimonio arqueológico de Guatemala.</p></aside><section class="panel"><div class="login-card"><span class="eyebrow">Gestión del patrimonio</span><h2>GeoArqueo Gestor</h2><p class="muted">Bienvenido. Ingresa con tu cuenta autorizada.</p><form><label for="email">Correo electrónico</label><input id="email" type="email" autocomplete="username" required><label for="password">Contraseña</label><div class="password"><input id="password" type="password" autocomplete="current-password" required><button type="button" id="toggle" aria-pressed="false">Mostrar</button></div><button class="primary" type="submit">Iniciar sesión</button><p class="status" role="status"></p></form><p class="foot">Acceso exclusivo para usuarios autorizados.</p></div></section></div>`;
  const form=root.querySelector('form'), status=root.querySelector('.status'), password=root.querySelector('#password'), toggle=root.querySelector('#toggle'), submit=form.querySelector('[type=submit]');
  status.textContent=message;
  toggle.onclick=()=>{const show=password.type==='password';password.type=show?'text':'password';toggle.textContent=show?'Ocultar':'Mostrar';toggle.setAttribute('aria-pressed',String(show));};
  if(!supabase){submit.disabled=true;status.textContent='Configura la URL y clave pública de Supabase en .env.local.';return;}
  form.onsubmit=async e=>{
    e.preventDefault();submit.disabled=true;status.textContent='Verificando acceso…';
    try{
      const {data,error}=await supabase.auth.signInWithPassword({email:root.querySelector('#email').value.trim(),password:password.value});
      password.value='';
      if(error||!data.session){status.textContent='No fue posible iniciar sesión. Verifica tus credenciales.';return;}
      await resolveSession(data.session);
    }catch{status.textContent='No fue posible conectar. Intenta nuevamente.';}
    finally{submit.disabled=false;}
  };
}
async function logout(button,status){
  button.disabled=true;
  try{const {error}=await supabase.auth.signOut();if(error)throw error;revision++;login();}
  catch{status.textContent='No se pudo cerrar sesión. Intenta nuevamente.';button.disabled=false;}
}
function sessionView(session,role,message=''){
  if(role){dashboard(root,supabase,session,role,logout);return;}
  root.innerHTML='<section class="session"><span class="eyebrow">GeoArqueo Gestor</span><h2 id="heading"></h2><p id="account"></p><p id="role"></p><p class="muted" id="message"></p><button class="secondary" id="logout">Cerrar sesión</button><p class="status" role="status"></p></section>';
  root.querySelector('#heading').textContent=role?'Bienvenido':'Acceso no autorizado';
  root.querySelector('#account').textContent=session.user.email||'Cuenta autenticada';
  root.querySelector('#role').textContent=role?'Rol: '+role:'Sin perfil autorizado';
  root.querySelector('#message').textContent=message||'Sesión activa. El panel y catálogo se incorporarán en el siguiente hito.';
  root.querySelector('#logout').onclick=async()=>{
    const button=root.querySelector('#logout'),status=root.querySelector('.status');button.disabled=true;
    try{const {error}=await supabase.auth.signOut();if(error)throw error;revision++;login();}
    catch{status.textContent='No se pudo cerrar sesión. Intenta nuevamente.';button.disabled=false;}
  };
}
async function resolveSession(session){
  const current=++revision;
  if(!session){login();return;}
  root.innerHTML='<section class="session" role="status">Verificando permisos…</section>';
  try{
    const {data,error}=await supabase.rpc('mi_rol');
    if(current!==revision)return;
    if(error||!roles.has(data)){sessionView(session,null,'No se pudo verificar un perfil autorizado. Contacta al administrador.');return;}
    sessionView(session,data);
  }catch{if(current===revision)sessionView(session,null,'No se pudo verificar el perfil.');}
}
if(!supabase){login();}
else{
  root.innerHTML='<section class="session" role="status">Restaurando sesión…</section>';
  supabase.auth.onAuthStateChange((event,session)=>{
    if(event==='INITIAL_SESSION'||event==='SIGNED_OUT'||event==='SIGNED_IN'||event==='USER_UPDATED'){
      setTimeout(()=>resolveSession(session),0);
    }
  });
}
