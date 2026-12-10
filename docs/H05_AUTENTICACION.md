# H05.1–H05.3 — Autenticación
H04: responsable confirmó 110 fuentes en Supabase. Pruebas del importador actualizado siguen pendientes.
## Implementación
src/styles/main.css: diseño adaptable verde, panel de marca sin fotografía (pendiente imagen propia).
src/main.js: formulario, signInWithPassword, restauración de sesión mediante onAuthStateChange, RPC mi_rol, pantalla de sesión y cierre. Sin registro público. Sin perfil válido no se muestra contenido protegido. RLS es la autoridad de seguridad, no la interfaz.
src/services/client.js: URL y clave publicable desde Vite. Nunca service_role ni contraseña en repositorio.
## Instalación local
git pull
npm install
Crear .env.local desde .env.example con VITE_SUPABASE_URL y VITE_SUPABASE_PUBLISHABLE_KEY. No compartir valores privados.
npm run dev
Abrir URL indicada por Vite.
npm run build
## Protocolo de aceptación (pendiente)
1. Sin configuración: formulario deshabilitado y mensaje.
2. Credenciales incorrectas: error sin sesión.
3. Administrador válido: pantalla de sesión y rol administrador.
4. Recargar: restaurar sesión y rol.
5. Cerrar sesión: regresar al formulario; recargar sin sesión.
6. Usuario autenticado sin perfil: acceso no autorizado; cierre disponible.
7. Colaborador y revisor: rol correspondiente; comprobar RLS con cuentas de prueba y no con SQL Editor privilegiado.
8. Móvil: formulario sin desbordamiento, teclado y foco visibles.
9. Compilación Vite sin errores.
## Evidencia
Código publicado, sintaxis JS comprobada mediante compilación de función sin imports. No se ha ejecutado Vite, navegador ni autenticación real. No se han cambiado tablas ni configuración de Supabase. Panel de indicadores y catálogo pendientes H05.4–6. Pruebas RLS reales pendientes H05.7. No habilitar colaboradores externos hasta completar aceptación.
