# ANDARA · publicación con Netlify Identity

El paquete conserva la portada pública en `/` y `/web.html`. El acceso del equipo vive en `/acceso.html`; el CRM se sirve en `/crm.html` solo a cuentas con rol `admin`, `veterinario` o `recepcion`.

## Publicar en el mismo sitio de Netlify

1. En Netlify abre el proyecto `clinicaveterinaria-andara` y entra a **Identity → Enable Identity**.
2. En **Identity → Registration**, cambia el registro a **Invite only**.
3. En **Identity → Users**, crea/invita tu primera cuenta. Asigna a esa cuenta el rol `admin` antes de entrar al CRM. Esta primera asignación se hace desde Netlify; después podrás invitar y administrar perfiles desde la sección **Equipo**.
4. Descarga y extrae esta carpeta en tu computadora. Abre PowerShell dentro de ella y ejecuta:

   ```powershell
   npm install
   npx netlify-cli login
   npx netlify-cli link
   npm run build
   npx netlify-cli deploy --prod
   ```

   En `netlify link`, selecciona el sitio existente `clinicaveterinaria-andara`. Este paso compila el acceso y publica también la función segura de administración; arrastrar solo los HTML no publica esa función.
5. Comprueba en Netlify que la portada aparece en la URL principal, que `/acceso.html` muestra los tres perfiles y que el CRM solo abre después de iniciar sesión.

## Crear y administrar cuentas

Entra a `/acceso.html` con la cuenta que tenga rol `admin`. Abre **Equipo** en el menú para invitar personas con correo y perfil. El personal recibe un enlace para establecer su propia contraseña. Las cuentas requieren un correo válido y el sitio debe tener Identity activo.

Si cambias el rol de una cuenta, esa persona debe cerrar sesión e iniciar sesión de nuevo para que el token recoja el permiso actualizado.

## Límites del prototipo

La autenticación y los permisos sí se verifican en Netlify Identity y en la función del servidor. Los registros actuales del CRM (clientes, citas y expedientes) todavía se guardan en el navegador de cada dispositivo; no se sincronizan entre las personas del equipo. Para usar datos reales compartidos habría que conectar una base de datos y migrar el almacenamiento local.

La insignia “Powered by Netlify” es parte de la capa gratuita. El CTA de WhatsApp queda elevado sobre esa insignia, con un mensaje listo para enviar; la insignia seguirá visible.
