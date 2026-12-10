# GeoArqueo Gestor — MVP 0.1

## Arquitectura
Interfaz estática JavaScript/Vite, GitHub Pages previsto, Supabase Auth y PostgreSQL. No requiere Vercel. El código público no contiene credenciales administrativas ni datos restringidos.

## Instalación
1. Crear proyecto Supabase vacío. Ejecutar database/migrations/001_initial.sql una sola vez desde SQL Editor.
2. Crear usuario desde Authentication y asignar su UUID en public.perfiles con rol administrador mediante SQL Editor. Desactivar registro público y acceso anónimo.
3. Ejecutar database/tests/001_security_checks.sql. Esperado: seis tablas con RLS, siete políticas, sin SELECT anónimo ni UPDATE/DELETE autenticado; INSERT valor permitido, autor y estado denegados.
4. Copiar .env.example a .env.local; configurar URL y clave publishable (no service_role ni contraseña). Instalar Node compatible con Vite y ejecutar npm install, npm run dev y npm run build. Publicar dist en alojamiento estático. Compilación y despliegue pendientes de prueba.

## Modelo
perfiles: UUID de auth.users y rol. sitios: identificador estable, nombre, departamento, municipio, región, temporalidad, primer reporte, hallazgos. sitios_caracteristicas: clave sitio/tipo, estado y evidencia. fuentes: referencia, página, URL y sitio. aportes: autor, campo, valor JSON, fuente, estado y revisión. auditoria: actor, acción, detalle y aporte.
Los nombres territoriales y temporalidad son texto en esta versión. No almacenar coordenadas sensibles. Las tablas oficiales no permiten escritura directa desde clientes autenticados. Aprobación, auditoría automática y exportación pública aún no implementadas.

## Importación
Usar scripts/importar_fichas.py para validar JSON local y generar SQL transaccional sin sobrescribir fichas. Revisar el informe y ejecutar SQL como administrador en SQL Editor. No publicar archivos privados ni SQL generado con datos restringidos. El piloto importa identificación y referencias, no narrativas preliminares ni características sin validar. Conservar fuente original.

## Portabilidad
Versionar migraciones, conservar código y dependencias, respaldar datos PostgreSQL con herramientas compatibles con la versión instalada. Exportar por separado usuarios, configuración Auth y objetos Storage si se incorporan. No asumir que un dump de public restaura autenticación. Para migrar a Supabase autogestionado o PostgreSQL con API propia, adaptar servicios de autenticación y datos, probar restauración aislada, RLS, sesiones, integridad, exportaciones y reversión antes del cambio de DNS. Mantener respaldos cifrados fuera del proveedor.

## Estado
Instalación de seis tablas, comprobaciones estructurales y administrador confirmados por el responsable. Pruebas funcionales de roles, compilación, restauración, importación y despliegue pendientes. No habilitar colaboradores externos hasta superar pruebas de autorización.
