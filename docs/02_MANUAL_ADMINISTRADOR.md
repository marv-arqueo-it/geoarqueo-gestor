# Manual de administración

Crear cuentas individualmente desde Supabase Authentication; mantener registro público deshabilitado. Asignar el UUID en public.perfiles con rol administrador, revisor o colaborador mediante administración autorizada de SQL. No compartir cuentas. Para retirar acceso, retirar perfil y revocar sesiones según herramientas Auth; comprobar denegación efectiva. No eliminar usuarios con referencias históricas sin evaluar integridad.

Administrador: catálogo, aportes, revisión independiente y autorización/revocación de exportaciones. Revisor: revisión independiente y consulta de autorizaciones. Colaborador: consulta de catálogo y aportes propios, registro de propuestas y archivos propios. No confundir menú con permisos efectivos. Usuarios y Configuración no deben considerarse módulos completos de administración Auth.

Revisar auditoría, errores, pendientes y respaldos semanalmente. Mantener cuentas externas deshabilitadas hasta cierre de seguridad y carga departamental.
