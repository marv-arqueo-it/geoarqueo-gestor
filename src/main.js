import './styles/main.css';
import { supabase } from './services/client.js';
const root=document.querySelector('#app');
root.innerHTML='<header>Arqueología Guatemalteca</header><section><h1>GeoArqueo Gestor</h1><p>Gestión colaborativa del patrimonio arqueológico</p><p id="status"></p></section>';
document.querySelector('#status').textContent=supabase?'Configuración disponible. Autenticación pendiente.':'Configura las variables de entorno para conectar Supabase.';
