# H05.7 — Seguridad multirrol
Estado: lectura 5/6 confirmada; H05.7B/C pruebas SQL aceptadas, API pendiente. Usar cuentas de prueba creadas por administrador en Auth; asignar perfiles por UUID mediante SQL Editor. No guardar contraseñas ni tokens en GitHub. Preferir entorno aislado para pruebas de escritura.
## Preparación
Crear revisor, colaborador A, colaborador B y usuario sin perfil. Confirmar correo. Insertar perfiles solo para los tres primeros con sus UUID reales. No modificar perfil administrador.
## Pruebas de interfaz
Administrador: menú completo. Revisor: revisión visible, usuarios/configuración ocultos. Colaborador: revisión/usuarios/configuración ocultos. Sin perfil: acceso denegado, cierre disponible. Anónimo: login.
## Pruebas de API/RLS
Usar cliente Supabase con clave publicable y sesión real de cada cuenta, nunca service_role ni SQL Editor privilegiado como evidencia RLS. Anónimo y sin perfil: no obtener fichas ni fuentes. Los tres roles autorizados: leer sitios y fuentes. Colaborador A y B: cada uno solo lee aportes propios; revisor y administrador leen ambos. Probar en entorno aislado inserción válida de aporte pendiente y denegación al especificar autor/estado, UPDATE/DELETE directo de sitios y aportes. Verificar que no cambió ningún registro. Auditoría: colaborador no obtiene filas; revisor y administrador pueden leer. Distinguir resultado vacío por RLS de error de permisos. No confundir menú oculto con seguridad de API.
## Aceptación
Registrar cuenta/rol (sin secretos), operación, resultado esperado, resultado real, fecha y evidencia sanitizada. No habilitar colaboradores externos hasta aprobar pruebas. H05.4–6: captura del responsable confirma menú y 110 fichas; restantes pruebas pendientes. H05.8: iconos, menú fijo, limpiar filtros y municipio pendiente publicados; verificar navegador y build. Logo y nombre pendientes.

## Evidencia 2026-12-10
Responsable confirma 9/9 pruebas visuales y build: iconos, menú fijo, limpiar filtros, municipio pendiente, acceso administrador, menú revisor, restricciones colaborador, denegación sin perfil y compilación. Capturas SQL confirman seis tablas con RLS y siete políticas esperadas; condiciones parcialmente truncadas. Pruebas funcionales de lectura aceptadas; escritura y aislamiento pendientes. H05.8 refinamientos implementados aceptados; logo y nombre pendientes.

## H05.7A — aceptación 2026-12-10
Responsable confirma 6/6: anónimo, administrador, revisor, colaborador A, colaborador B y sin perfil. Evidencia compartida: anónimo HTTP 401/42501 en sitios y fuentes; revisor y colaborador HTTP 206, 110 registros por tabla, una fila recuperada; sin perfil HTTP 200, cero filas y conteo cero. Administrador y segundo colaborador confirmados por responsable. No equivale a aceptación de escritura ni aislamiento.

## Actualización 2026-12-10
Se rectifica la aceptación anterior de lectura: el responsable informó que inicialmente existía un solo colaborador. La prueba API del segundo colaborador queda pendiente de evidencia. El script 002, versión f1ddf64, exige dos colaboradores, un revisor y un administrador y simula sus identidades bajo authenticated en un único bloque DO con reversión. El responsable reporta Success. No rows returned y cero aportes de prueba restantes. Se aceptan las comprobaciones SQL de escritura restringida y aislamiento, no la validación integral API. Pendientes: lectura API del segundo colaborador, escritura y aislamiento por sesiones reales, auditoría y escritura sin perfil. No se modificaron políticas.
