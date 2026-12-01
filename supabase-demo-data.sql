-- Datos de práctica marcados DEMO para que los módulos no aparezcan vacíos.
-- Ejecutar solo después de supabase-complement.sql y supabase-advanced.sql.
-- Son nombres y contactos ficticios; no representan clientes reales.
do $$
declare
  a uuid := 'd0000000-0000-4000-8000-000000000001';
  b uuid := 'd0000000-0000-4000-8000-000000000002';
  c uuid := 'd0000000-0000-4000-8000-000000000003';
  pa uuid := 'd1000000-0000-4000-8000-000000000001';
  pb uuid := 'd1000000-0000-4000-8000-000000000002';
  pc uuid := 'd1000000-0000-4000-8000-000000000003';
begin
  insert into public.propietarios(id,nombre,celular,correo,consentimiento_comercial,consentimiento_fecha,consentimiento_canal,consentimiento_finalidad,documento_tipo,documento_numero,notas,preferencias)
  values
    (a,'DEMO · Ana Robles','900000001','ana.demo@example.test',true,now(),'WhatsApp','Ejemplo de marketing; no enviar','DNI','00000001','REGISTRO DE PRUEBA DEMO','{"communication":["WhatsApp"]}'::jsonb),
    (b,'DEMO · Luis Paredes','900000002','luis.demo@example.test',false,null,null,null,'DNI','00000002','REGISTRO DE PRUEBA DEMO','{}'::jsonb),
    (c,'DEMO · Carla Núñez','900000003','carla.demo@example.test',true,now(),'Correo electrónico','Ejemplo de marketing; no enviar','DNI','00000003','REGISTRO DE PRUEBA DEMO','{"communication":["Correo electrónico"]}'::jsonb)
  on conflict(id) do nothing;

  insert into public.mascotas(id,propietario_id,nombre,especie,raza,sexo,fecha_nacimiento,peso_kg,antecedentes,alergias,tratamientos,observaciones,esterilizada,calificacion,servicios)
  values
    (pa,a,'DEMO · Nube','Perro','Mestizo','Hembra',(current_date-interval '3 years')::date,12.4,'Demo: control preventivo','Ninguna conocida','Ninguno','Ficha de práctica; sustituir con atención real','Sí',5,'[]'::jsonb),
    (pb,b,'DEMO · Bruno','Perro','Labrador','Macho',(current_date-interval '2 years')::date,24.1,'Demo: vacuna pendiente','Ninguna conocida','Ninguno','Ficha de práctica; sustituir con atención real','No',4,'[]'::jsonb),
    (pc,c,'DEMO · Misha','Gato','Doméstico de pelo corto','Hembra',(current_date-interval '4 years')::date,4.6,'Demo: control anual','Ninguna conocida','Ninguno','Ficha de práctica; sustituir con atención real','Sí',5,'[]'::jsonb)
  on conflict(id) do nothing;

  insert into public.crm_records(collection,record_id,payload,updated_at) values
    ('interactions','d2000000-0000-4000-8000-000000000001',jsonb_build_object('id','d2000000-0000-4000-8000-000000000001','clientId',a,'clientName','DEMO · Ana Robles','date',current_date,'channel','WhatsApp','kind','Seguimiento','rating',0,'note','DEMO: Hola, Ana. ¿Cómo sigue Nube después de su control? Podemos ayudarte a agendar su próxima visita.','demo',true),now()),
    ('interactions','d2000000-0000-4000-8000-000000000002',jsonb_build_object('id','d2000000-0000-4000-8000-000000000002','clientId',b,'clientName','DEMO · Luis Paredes','date',current_date-1,'channel','Llamada','kind','Interacción','rating',0,'note','DEMO: Se explicó el calendario de vacunación de Bruno y se ofreció horario para la próxima semana.','demo',true),now()),
    ('opportunities','d3000000-0000-4000-8000-000000000001',jsonb_build_object('id','d3000000-0000-4000-8000-000000000001','clientId',a,'clientName','DEMO · Ana Robles','title','DEMO · Control preventivo de Nube','amount',85,'status','Recurrencia','note','DEMO: Seguimiento sugerido para el siguiente control.','demo',true),now()),
    ('reminders','d4000000-0000-4000-8000-000000000001',jsonb_build_object('id','d4000000-0000-4000-8000-000000000001','clientId',b,'petId',pb,'petName','DEMO · Bruno','type','Vacuna','date',current_date+7,'note','DEMO: revisar próxima dosis; confirmar con el profesional.','message','DEMO: Hola, Luis. Te contactamos para coordinar el control de Bruno. Este es un mensaje de práctica; no fue enviado.','status','Pendiente','demo',true),now()),
    ('claims','d5000000-0000-4000-8000-000000000001',jsonb_build_object('id','d5000000-0000-4000-8000-000000000001','interactionId','d2000000-0000-4000-8000-000000000003','clientId',c,'clientName','DEMO · Carla Núñez','date',current_date-2,'rating',2,'description','DEMO: La familia solicita revisar el tiempo de espera de una atención de práctica.','status','Pendiente de revisión','demo',true),now())
  on conflict(collection,record_id) do nothing;

  insert into public.crm_appointments(id,code,client_id,pet_id,owner_name,document_type,document_number,phone,pet_name,species,breed,sex,reason,specialty,date,time,status,veterinarian,consultorio,service,start_time,end_time,reminder_status,no_show)
  values
    ('d6000000-0000-4000-8000-000000000001','DEMO-CITA-001',a,pa,'DEMO · Ana Robles','DNI','00000001','900000001','DEMO · Nube','Perro','Mestizo','Hembra','Control preventivo de práctica','Medicina interna',current_date+2,'10:00','Pendiente de confirmación','Dra. Demo','Consultorio DEMO 1','Control preventivo','10:00','10:30','Pendiente',false),
    ('d6000000-0000-4000-8000-000000000002','DEMO-CITA-002',b,pb,'DEMO · Luis Paredes','DNI','00000002','900000002','DEMO · Bruno','Perro','Labrador','Macho','Vacunación de práctica','Medicina interna',current_date+2,'11:00','Confirmada','Dr. Demo','Consultorio DEMO 1','Vacunación','11:00','11:30','Pendiente',false)
  on conflict(id) do nothing;

  insert into public.crm_reclamos(id,codigo,tipo,propietario_id,mascota_id,responsable,estado,fecha_recepcion,dias_habiles,fecha_limite,detalle,respuesta,causa)
  values('d7000000-0000-4000-8000-000000000001','DEMO-REC-001','Queja',c,pc,'Equipo DEMO','Abierto',current_date-3,5,current_date+2,'DEMO: la familia solicita información sobre una atención de práctica.','DEMO: pendiente de respuesta del equipo.','Ejemplo ficticio para conocer el flujo del módulo.')
  on conflict(id) do nothing;

  insert into public.crm_campanas(id,nombre,segmento,objetivo,publico,oferta,mensaje,canal,fecha_inicio,fecha_fin,presupuesto,valor_conversion,kpi_objetivo,estado,es_simulacion)
  values('d8000000-0000-4000-8000-000000000001','DEMO · Control preventivo','Todos','Ejemplo de retención','Clientes con consentimiento de WhatsApp','Recordatorio de control','DEMO: Hola, Ana. Te compartimos un recordatorio para coordinar el control preventivo de Nube. Mensaje de práctica; no enviar.','WhatsApp',current_date,current_date+14,30,85,'Respuesta simulada 18%','Borrador',true)
  on conflict(id) do nothing;

  insert into public.transacciones(id,fecha,propietario_id,mascota_id,producto_id,cantidad,monto,metodo_pago,estado,tipo,detalle,categoria,responsable)
  values
    ('d9000000-0000-4000-8000-000000000001',current_date-4,a,pa,null,1,85,'Yape','Pagado','venta',jsonb_build_object('id','d9000000-0000-4000-8000-000000000001','date',current_date-4,'clientId',a,'petId',pa,'description','DEMO · Control preventivo Nube','total',85,'paid',85,'balance',0,'status','Pagado','method','Yape','payments',jsonb_build_array(jsonb_build_object('date',current_date-4,'amount',85,'method','Yape')),'demo',true),'Atención DEMO','Equipo DEMO'),
    ('d9000000-0000-4000-8000-000000000002',current_date-2,b,pb,null,1,120,'Efectivo','Pendiente','venta',jsonb_build_object('id','d9000000-0000-4000-8000-000000000002','date',current_date-2,'clientId',b,'petId',pb,'description','DEMO · Vacuna Bruno','total',120,'paid',0,'balance',120,'status','Pendiente','method','Efectivo','payments','[]'::jsonb,'demo',true),'Atención DEMO','Equipo DEMO'),
    ('d9000000-0000-4000-8000-000000000003',current_date-1,null,null,null,1,45,'Transferencia','Pagado','egreso',jsonb_build_object('id','d9000000-0000-4000-8000-000000000003','date',current_date-1,'description','DEMO · Insumos de práctica','category','Operación DEMO','amount',45,'status','Pagado','method','Transferencia','responsible','Equipo DEMO','demo',true),'Gasto DEMO','Equipo DEMO')
  on conflict(id) do nothing;

  insert into public.crm_compromisos_financieros(id,tipo,concepto,tercero,monto,pagado,fecha_emision,fecha_vencimiento,estado,linea,notas)
  values
    ('da000000-0000-4000-8000-000000000001','Por cobrar','DEMO · Saldo de atención','DEMO · Luis Paredes',120,0,current_date-2,current_date+5,'Pendiente','Servicio veterinario','Registro ficticio de práctica.'),
    ('da000000-0000-4000-8000-000000000002','Por pagar','DEMO · Insumo veterinario','Proveedor DEMO',45,0,current_date-1,current_date+10,'Pendiente','Insumos','Registro ficticio de práctica.'),
    ('da000000-0000-4000-8000-000000000003','Sueldo','DEMO · Turno de práctica','Equipo DEMO',100,0,current_date,current_date+15,'Pendiente','Personal','Registro ficticio de práctica.')
  on conflict(id) do nothing;
end $$;
