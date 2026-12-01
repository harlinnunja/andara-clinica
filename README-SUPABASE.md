# ANDARA CRM con Supabase

## Antes de publicar

1. En Supabase, abre **SQL Editor** y ejecuta el contenido de `supabase-complement.sql` una vez.
2. Verifica que las tablas base (`profiles`, `propietarios`, `mascotas`, `proveedores`, `productos` y `transacciones`) estén disponibles en el esquema `public` y que sus políticas RLS permitan a los roles autorizados consultar, crear y editar registros. La eliminación debe seguir limitada al rol `admin`.
3. En **Authentication**, crea las cuentas del personal. Después agrega en `profiles` una fila con el mismo `id` de Auth, el nombre y uno de estos roles: `admin`, `operador` o `jurado`.
4. En **Authentication > URL Configuration**, agrega el dominio de Netlify a las URL permitidas para que Supabase Auth acepte la sesión.

## Publicar en GitHub y Netlify

Sube el contenido de esta carpeta a la raíz del repositorio y publica desde la raíz en Netlify. No hace falta un paso de compilación. El acceso del panel se abre en `crm.html`; el enlace `acceso.html` ahora dirige a ese inicio de sesión.

La aplicación usa el URL del proyecto y la clave pública `publishable` en `supabase-config.js`. No requiere una clave `service_role` ni credenciales privadas en GitHub.

## Qué se guarda

- Propietarios y mascotas: `propietarios` y `mascotas`.
- Proveedores e inventario: `proveedores` y `productos`.
- Ventas, compras y egresos: `transacciones`.
- Recordatorios, interacciones, oportunidades, caja, reclamos y ajustes de la web: `crm_records` y `crm_public_settings`.
- Solicitudes de cita: `crm_appointments`. El sitio público consulta únicamente los horarios ocupados, no los datos de otros clientes.

Los registros que sigan únicamente en el almacenamiento del navegador de una instalación anterior no se importan automáticamente. Si necesitas conservarlos, expórtalos desde ese navegador antes de reemplazar la versión publicada.
