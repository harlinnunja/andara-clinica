# ANDARA CRM: Supabase y módulos A1–A9

## Publicación en GitHub Pages

1. En el repositorio `andara-clinica`, sube **todo el contenido** de esta carpeta a la raíz de la rama `main`, reemplazando los archivos anteriores. Incluye la carpeta oculta `.github`.
2. En **Settings → Secrets and variables → Actions → Variables**, crea `NEXT_PUBLIC_SUPABASE_URL` y `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY`. Usa la URL y la clave `publishable` de Supabase. No pongas una clave `service_role`.
3. En **Settings → Pages**, cambia el origen a **GitHub Actions**. En la pestaña **Actions**, espera a que termine el flujo “Publicar ANDARA en GitHub Pages”.
4. El sitio público abre en `https://harlinnunja.github.io/andara-clinica/`; el CRM de personal está en `https://harlinnunja.github.io/andara-clinica/crm.html`.

## Preparar Supabase (una sola vez)

En **Supabase → SQL Editor**, ejecuta los archivos en este orden:

1. `supabase-complement.sql`
2. `supabase-advanced.sql`
3. `supabase-petshop.sql`
4. Opcional: `supabase-demo-data.sql` para llenar los módulos con registros ficticios identificados como DEMO.

También puedes usar `supabase-todo-en-uno.sql`, que junta esos cuatro archivos en el orden correcto e incluye ejemplos DEMO. Está pensado para el proyecto Supabase de ANDARA que ya tiene las tablas base del CRM. Pégalo completo en una consulta nueva del SQL Editor y ejecútalo una sola vez.

El segundo archivo agrega lotes, movimientos, atenciones, agenda interna, casos de reclamo, campañas y compromisos financieros. El tercero agrega pedidos PET SHOP, comprobantes privados y el registro automático en Finanzas cuando se verifica el pago. Ejecuta cada archivo completo, de uno en uno.

Si ya habías ejecutado `supabase-petshop.sql`, vuelve a ejecutarlo después de subir esta versión. El script agrega los campos del catálogo y los ejemplos DEMO de farmacia sin reemplazar los productos existentes. En el CRM, abre **Farmacia veterinaria** para agregar, editar o retirar productos. Retirar oculta el producto de la web y conserva los pedidos anteriores. Los artículos DEMO no se pueden comprar; desmárcalos, completa un precio real y los demás datos antes de publicarlos.

En **Authentication → Users**, crea los tres usuarios de prueba (admin, operador y jurado). En `profiles`, cada fila debe usar el mismo `id` del usuario Auth y su rol correspondiente. No pongas contraseñas ni tokens en el repositorio. En **Authentication → URL Configuration**, agrega el dominio GitHub Pages como URL permitida.

El archivo publicado `supabase-config.js` se genera al desplegar y contiene la URL y la clave pública `publishable` para que el navegador se conecte a Supabase. El código fuente de GitHub no guarda la clave. Nunca uses `service_role` en una aplicación de navegador.

## Módulos nuevos

- **Atención:** consulta, vacuna, dosis, próxima vacuna, desparasitación, peso, insumos por lote y cobro. Una función transaccional guarda la atención, actualiza la historia y el CRM, descuenta inventario y registra el cargo.
- **Clientes / CRM:** consentimiento por canal, peso e historial médico, segmentación RFM, puntos de fidelidad (1 punto por cada S/ 10 cobrados; canje registrado), alertas de próxima dosis y métricas de retención, abandono, frecuencia, ticket y CLV histórico promedio.
- **Citas:** asignación de veterinario, consultorio y servicio; evita cruces de horario; permite reprogramar, cancelar, marcar inasistencia y simular recordatorio.
- **Marketing:** propuestas por segmento con objetivo, público, oferta, mensaje, canal, calendario, presupuesto y KPI. Requiere aprobación humana. Los indicadores de respuesta, conversión, costo y retorno son **simulados**; no se envían mensajes. La propuesta de texto usa reglas/plantillas, no un servicio externo de IA ni genera diagnósticos o recetas.
- **Inventario / proveedores / finanzas / reclamos:** lotes, movimientos, mínimos y vencimientos; evaluación con fechas de entrega; sueldos y cuentas por pagar/cobrar; seguimiento de quejas y reclamos con vencimiento en días hábiles, máximo 15.
- **Tableros:** indicadores por módulo y tablero general con filtros de fechas. Las pantallas abiertas se actualizan con Supabase Realtime.
- **Pedidos PET SHOP:** compra desde el carrito, datos de envío, Yape o BCP, comprobante privado, código único y seguimiento desde el CRM. La confirmación por correo requiere configurar un proveedor de correo. La boleta tributaria requiere un proveedor autorizado y datos fiscales de ANDARA.
- **Farmacia veterinaria:** catálogo compartido entre la web y el CRM. Administración y operación pueden agregar, editar, activar u ocultar productos; los cambios activos se reflejan en la web. Los productos de muestra están marcados DEMO y no se pueden comprar hasta completarlos.
- **Solicitar cita y Registrarse:** son acciones separadas. “Solicitar cita” abre la agenda de solicitud; “Registrarse” abre el formulario de datos de familia y mascota.
- **Ejemplos DEMO:** nombres, conversaciones, citas, reclamos, campaña y registros financieros ficticios. La campaña queda como borrador; no se envía.

Marketing cuenta con filtro de consentimiento explícito por canal. El módulo es una demostración sin envío y debe revisarse con la clínica antes de usar datos reales o iniciar campañas.

## Comprobación rápida

1. Inicia sesión como operador y registra un propietario con celular de 9 dígitos y su consentimiento.
2. Registra mascota con peso, un producto con stock y proveedor.
3. En Inventario, crea un lote con vencimiento.
4. Crea dos citas para el mismo veterinario o consultorio en el mismo horario: la segunda debe rechazarse.
5. Registra una atención con vacuna, próxima dosis, lote e importe. Comprueba que cambian historia, existencias, CRM, Finanzas y puntos.
6. Registra un reclamo y verifica su fecha límite; crea campaña, apruébala y ejecuta solo la simulación.
7. Abre el CRM en otro dispositivo/sesión para comprobar el refresco y los tableros.
8. Haz una compra de prueba en PET SHOP con comprobante de prueba. En CRM → Pedidos PET SHOP abre el pedido, verifica el comprobante y cambia el estado. Comprueba que el cobro aparezca en Finanzas una sola vez.

## Límites de la demo

- La aprobación de campaña no envía mensajes. Las métricas de campaña son simuladas.
- El CLV se presenta como ingreso histórico promedio por cliente, no como pronóstico.
- El cómputo de días hábiles excluye sábados y domingos; no integra feriados.
- Los registros guardados solo en el navegador de la versión anterior no se importan automáticamente.
- Los registros «DEMO» son ficticios. El archivo `supabase-demo-data.sql` es opcional y puede omitirse.
