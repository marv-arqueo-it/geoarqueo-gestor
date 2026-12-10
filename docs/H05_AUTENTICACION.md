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

## Aceptación del responsable — 2026-12-09
10/10 pruebas reportadas superadas: carga login, mostrar/ocultar clave, rechazo de clave incorrecta, login administrador, rol administrador, persistencia F5, cierre, F5 sin sesión, móvil, npm run build. Incidencia de conexión resuelta al revisar URL API del proyecto. No equivale a aceptación RLS multirrol.
## H05.4–H05.6
Implementados src/dashboard.js, estilos y conexión desde sessionView. Menú por rol; módulos futuros muestran aviso. Inicio y Departamentos consultan sitios paginados en bloques de 100; indicadores calculados en memoria. Catálogo de solo lectura con búsqueda sin acentos, filtros, 12 fichas por página, detalles y fuentes bajo demanda. Sin migraciones ni escrituras de datos. Diseño inicial sin fotografía. Para escala futura, trasladar agregaciones y filtros al servidor.
## Pruebas pendientes del panel
Actualizar git pull, npm run dev. Verificar inicio con 110 fichas, 1 departamento, 100 fichas con municipio y 10 pendientes; comparar con SQL. Probar navegación, filtros combinados, búsqueda Acatán, paginación, detalle y fuente, estado vacío, móvil, cierre, recarga y npm run build. Repetir pruebas de roles y RLS H05.7 antes de invitar colaboradores. La compilación aprobada anteriormente corresponde a la versión de login, no al nuevo panel.
