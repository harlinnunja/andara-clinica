-- ANDARA CRM: ampliación para atención, lotes, agenda, reclamos,
-- campañas aprobadas y compromisos financieros.
-- Ejecutar una vez en Supabase SQL Editor después de supabase-complement.sql.

create extension if not exists pgcrypto;
create extension if not exists btree_gist;

-- Lotes individuales y trazabilidad de sus entradas y salidas.
create table if not exists public.crm_inventory_batches (
  id uuid primary key default gen_random_uuid(),
  producto_id bigint not null references public.productos(id) on delete restrict,
  lote text not null,
  vence date,
  stock_actual numeric(12,3) not null default 0 check (stock_actual >= 0),
  costo_unitario numeric(12,2) not null default 0 check (costo_unitario >= 0),
  created_at timestamptz not null default now(),
  unique (producto_id, lote)
);
alter table public.crm_inventory_batches enable row level security;
grant select, insert, update on public.crm_inventory_batches to authenticated;
drop policy if exists crm_inventory_batches_staff_read on public.crm_inventory_batches;
create policy crm_inventory_batches_staff_read on public.crm_inventory_batches
for select to authenticated using (
  exists (select 1 from public.profiles p where p.id = auth.uid() and p.rol in ('admin','operador','jurado'))
);
drop policy if exists crm_inventory_batches_staff_write on public.crm_inventory_batches;
create policy crm_inventory_batches_staff_write on public.crm_inventory_batches
for all to authenticated using (
  exists (select 1 from public.profiles p where p.id = auth.uid() and p.rol in ('admin','operador'))
) with check (
  exists (select 1 from public.profiles p where p.id = auth.uid() and p.rol in ('admin','operador'))
);
create index if not exists crm_inventory_batches_expiry_idx on public.crm_inventory_batches (vence);

-- Al migrar se crea un lote inicial por producto con existencias existentes.
insert into public.crm_inventory_batches (producto_id, lote, vence, stock_actual, costo_unitario)
select p.id,
       coalesce(nullif(trim(p.lote), ''), 'INICIAL-' || left(replace(p.id::text, '-', ''), 8)),
       p.vencimiento,
       greatest(coalesce(p.stock, 0), 0),
       greatest(coalesce(p.costo, 0), 0)
from public.productos p
where coalesce(p.stock, 0) > 0
on conflict (producto_id, lote) do nothing;

create table if not exists public.crm_inventory_movements (
  id uuid primary key default gen_random_uuid(),
  producto_id bigint not null references public.productos(id) on delete restrict,
  lote_id uuid references public.crm_inventory_batches(id) on delete restrict,
  atencion_id uuid,
  tipo text not null check (tipo in ('entrada','salida','uso_atencion','ajuste')),
  cantidad numeric(12,3) not null check (cantidad > 0),
  motivo text not null,
  usuario_id uuid references auth.users(id),
  created_at timestamptz not null default now()
);
alter table public.crm_inventory_movements enable row level security;
grant select on public.crm_inventory_movements to authenticated;
drop policy if exists crm_inventory_movements_staff_read on public.crm_inventory_movements;
create policy crm_inventory_movements_staff_read on public.crm_inventory_movements
for select to authenticated using (
  exists (select 1 from public.profiles p where p.id = auth.uid() and p.rol in ('admin','operador','jurado'))
);
create index if not exists crm_inventory_movements_date_idx on public.crm_inventory_movements (created_at desc);

-- Extiende las solicitudes públicas con agenda interna por veterinario y consultorio.
alter table public.crm_appointments
  add column if not exists veterinarian text,
  add column if not exists consultorio text,
  add column if not exists service text,
  add column if not exists start_time time,
  add column if not exists end_time time,
  add column if not exists reminder_status text not null default 'Pendiente',
  add column if not exists no_show boolean not null default false,
  add column if not exists rescheduled_from uuid references public.crm_appointments(id);
grant insert on public.crm_appointments to authenticated;
drop policy if exists crm_appointments_staff_insert on public.crm_appointments;
create policy crm_appointments_staff_insert on public.crm_appointments
  for insert to authenticated
  with check (exists (select 1 from public.profiles p where p.id = auth.uid() and p.rol in ('admin','operador')));
do $$
begin
  if not exists (select 1 from pg_constraint where conname = 'crm_appointments_end_after_start') then
    alter table public.crm_appointments add constraint crm_appointments_end_after_start
      check (start_time is null or end_time is null or end_time > start_time);
  end if;
end $$;
update public.crm_appointments
set start_time = nullif(time, '')::time
where start_time is null and nullif(time, '') is not null;
create index if not exists crm_appointments_schedule_idx
  on public.crm_appointments (date, start_time, status);

-- No permite cruces de horario por veterinario ni por consultorio.
do $$
begin
  if not exists (select 1 from pg_constraint where conname = 'crm_appointments_vet_no_overlap') then
    alter table public.crm_appointments add constraint crm_appointments_vet_no_overlap
      exclude using gist (
        veterinarian with =,
        tsrange(date + start_time, date + end_time, '[)') with &&
      ) where (status <> 'Cancelada' and veterinarian is not null and start_time is not null and end_time is not null);
  end if;
  if not exists (select 1 from pg_constraint where conname = 'crm_appointments_room_no_overlap') then
    alter table public.crm_appointments add constraint crm_appointments_room_no_overlap
      exclude using gist (
        consultorio with =,
        tsrange(date + start_time, date + end_time, '[)') with &&
      ) where (status <> 'Cancelada' and consultorio is not null and start_time is not null and end_time is not null);
  end if;
end $$;

create table if not exists public.crm_atenciones (
  id uuid primary key default gen_random_uuid(),
  propietario_id bigint not null references public.propietarios(id) on delete restrict,
  mascota_id bigint not null references public.mascotas(id) on delete restrict,
  cita_id uuid references public.crm_appointments(id) on delete set null,
  fecha timestamptz not null default now(),
  veterinario text not null,
  consultorio text,
  servicio text not null,
  motivo text,
  hallazgos text,
  peso_kg numeric(8,3) check (peso_kg is null or peso_kg > 0),
  vacuna_producto_id bigint references public.productos(id) on delete set null,
  vacuna_nombre text,
  vacuna_dosis text,
  vacuna_proxima date,
  desparasitacion text,
  total numeric(12,2) not null default 0 check (total >= 0),
  pagado numeric(12,2) not null default 0 check (pagado >= 0 and pagado <= total),
  metodo_pago text,
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now()
);
alter table public.crm_atenciones enable row level security;
grant select on public.crm_atenciones to authenticated;
drop policy if exists crm_atenciones_staff_read on public.crm_atenciones;
create policy crm_atenciones_staff_read on public.crm_atenciones
for select to authenticated using (
  exists (select 1 from public.profiles p where p.id = auth.uid() and p.rol in ('admin','operador','jurado'))
);
create index if not exists crm_atenciones_pet_date_idx on public.crm_atenciones (mascota_id, fecha desc);

create table if not exists public.crm_reclamos (
  id uuid primary key default gen_random_uuid(),
  codigo text not null unique,
  tipo text not null check (tipo in ('Reclamo','Queja')),
  propietario_id bigint references public.propietarios(id) on delete set null,
  mascota_id bigint references public.mascotas(id) on delete set null,
  atencion_id uuid references public.crm_atenciones(id) on delete set null,
  responsable text not null,
  estado text not null default 'Abierto' check (estado in ('Abierto','En atención','Respondido','Cerrado')),
  fecha_recepcion date not null default current_date,
  dias_habiles smallint not null default 15 check (dias_habiles between 1 and 15),
  fecha_limite date not null,
  detalle text not null,
  respuesta text,
  causa text,
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (fecha_limite >= fecha_recepcion)
);
alter table public.crm_reclamos enable row level security;
grant select, insert, update on public.crm_reclamos to authenticated;
drop policy if exists crm_reclamos_staff_read on public.crm_reclamos;
create policy crm_reclamos_staff_read on public.crm_reclamos
for select to authenticated using (
  exists (select 1 from public.profiles p where p.id = auth.uid() and p.rol in ('admin','operador','jurado'))
);
drop policy if exists crm_reclamos_staff_write on public.crm_reclamos;
create policy crm_reclamos_staff_write on public.crm_reclamos
for all to authenticated using (
  exists (select 1 from public.profiles p where p.id = auth.uid() and p.rol in ('admin','operador'))
) with check (
  exists (select 1 from public.profiles p where p.id = auth.uid() and p.rol in ('admin','operador'))
);
create index if not exists crm_reclamos_due_idx on public.crm_reclamos (fecha_limite, estado);

create table if not exists public.crm_campanas (
  id uuid primary key default gen_random_uuid(),
  nombre text not null,
  segmento text not null,
  objetivo text not null,
  publico text not null,
  oferta text not null,
  mensaje text not null,
  canal text not null check (canal in ('WhatsApp','Correo electrónico','Llamada')),
  fecha_inicio date not null,
  fecha_fin date not null,
  presupuesto numeric(12,2) not null default 0 check (presupuesto >= 0),
  valor_conversion numeric(12,2) not null default 0 check (valor_conversion >= 0),
  kpi_objetivo text not null,
  estado text not null default 'Borrador' check (estado in ('Borrador','Aprobada','Simulada')),
  aprobada_por uuid references auth.users(id),
  aprobada_en timestamptz,
  alcance_simulado integer,
  respuestas_simuladas integer,
  conversiones_simuladas integer,
  costo_simulado numeric(12,2),
  retorno_simulado numeric(12,2),
  es_simulacion boolean not null default true,
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  check (fecha_fin >= fecha_inicio)
);
alter table public.crm_campanas enable row level security;
grant select, insert, update on public.crm_campanas to authenticated;
drop policy if exists crm_campanas_staff_read on public.crm_campanas;
create policy crm_campanas_staff_read on public.crm_campanas
for select to authenticated using (
  exists (select 1 from public.profiles p where p.id = auth.uid() and p.rol in ('admin','operador','jurado'))
);
drop policy if exists crm_campanas_staff_write on public.crm_campanas;
create policy crm_campanas_staff_write on public.crm_campanas
for all to authenticated using (
  exists (select 1 from public.profiles p where p.id = auth.uid() and p.rol in ('admin','operador'))
) with check (
  exists (select 1 from public.profiles p where p.id = auth.uid() and p.rol in ('admin','operador'))
);

create table if not exists public.crm_compromisos_financieros (
  id uuid primary key default gen_random_uuid(),
  tipo text not null check (tipo in ('Sueldo','Por pagar','Por cobrar')),
  concepto text not null,
  tercero text,
  monto numeric(12,2) not null check (monto > 0),
  pagado numeric(12,2) not null default 0 check (pagado >= 0 and pagado <= monto),
  fecha_emision date not null default current_date,
  fecha_vencimiento date,
  estado text not null default 'Pendiente' check (estado in ('Pendiente','Parcial','Pagado','Vencido')),
  linea text,
  notas text,
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now()
);
alter table public.crm_compromisos_financieros enable row level security;
grant select, insert, update on public.crm_compromisos_financieros to authenticated;
drop policy if exists crm_finanzas_staff_read on public.crm_compromisos_financieros;
create policy crm_finanzas_staff_read on public.crm_compromisos_financieros
for select to authenticated using (
  exists (select 1 from public.profiles p where p.id = auth.uid() and p.rol in ('admin','operador','jurado'))
);
drop policy if exists crm_finanzas_staff_write on public.crm_compromisos_financieros;
create policy crm_finanzas_staff_write on public.crm_compromisos_financieros
for all to authenticated using (
  exists (select 1 from public.profiles p where p.id = auth.uid() and p.rol in ('admin','operador'))
) with check (
  exists (select 1 from public.profiles p where p.id = auth.uid() and p.rol in ('admin','operador'))
);

-- Programa sencillo de puntos: cada S/ 10 efectivamente cobrados en una atención = 1 punto.
create table if not exists public.crm_loyalty_accounts (
  propietario_id bigint primary key references public.propietarios(id) on delete cascade,
  puntos integer not null default 0 check (puntos >= 0),
  updated_at timestamptz not null default now()
);
create table if not exists public.crm_loyalty_movements (
  id uuid primary key default gen_random_uuid(),
  propietario_id bigint not null references public.propietarios(id) on delete cascade,
  atencion_id uuid references public.crm_atenciones(id) on delete set null,
  tipo text not null check (tipo in ('Acumulación','Canje')),
  puntos integer not null check (puntos > 0),
  motivo text not null,
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now()
);
alter table public.crm_loyalty_accounts enable row level security;
alter table public.crm_loyalty_movements enable row level security;
grant select on public.crm_loyalty_accounts, public.crm_loyalty_movements to authenticated;
drop policy if exists crm_loyalty_accounts_staff_read on public.crm_loyalty_accounts;
create policy crm_loyalty_accounts_staff_read on public.crm_loyalty_accounts
for select to authenticated using (
  exists (select 1 from public.profiles p where p.id = auth.uid() and p.rol in ('admin','operador','jurado'))
);
drop policy if exists crm_loyalty_movements_staff_read on public.crm_loyalty_movements;
create policy crm_loyalty_movements_staff_read on public.crm_loyalty_movements
for select to authenticated using (
  exists (select 1 from public.profiles p where p.id = auth.uid() and p.rol in ('admin','operador','jurado'))
);

-- Normaliza las etapas anteriores al embudo solicitado.
update public.crm_records
set payload = jsonb_set(payload, '{status}', to_jsonb(case
  when payload->>'status' = 'Agendado' then 'Cita'
  else 'Consulta' end), true), updated_at = now()
where collection = 'opportunities' and payload->>'status' in ('Cotizado','En seguimiento','Agendado');

create or replace function public.crm_registrar_movimiento_lote(
  p_producto_id bigint, p_lote_id uuid, p_tipo text, p_cantidad numeric,
  p_motivo text, p_lote text default null, p_vence date default null,
  p_costo numeric default 0
) returns uuid
language plpgsql security definer set search_path = public as $$
declare v_lote_id uuid;
begin
  if not exists (select 1 from public.profiles where id = auth.uid() and rol in ('admin','operador')) then
    raise exception 'No tienes permiso para mover inventario.';
  end if;
  if p_cantidad is null or p_cantidad <= 0 or p_tipo not in ('entrada','salida') then
    raise exception 'Indica una cantidad mayor que cero y un movimiento válido.';
  end if;
  if p_tipo = 'entrada' then
    if coalesce(trim(p_lote), '') = '' then raise exception 'El lote es obligatorio para una entrada.'; end if;
    insert into public.crm_inventory_batches (producto_id,lote,vence,stock_actual,costo_unitario)
    values (p_producto_id,trim(p_lote),p_vence,p_cantidad,greatest(coalesce(p_costo,0),0))
    on conflict (producto_id,lote) do update
      set stock_actual = public.crm_inventory_batches.stock_actual + excluded.stock_actual,
          vence = coalesce(excluded.vence, public.crm_inventory_batches.vence),
          costo_unitario = case when excluded.costo_unitario > 0 then excluded.costo_unitario else public.crm_inventory_batches.costo_unitario end
    returning id into v_lote_id;
    update public.productos set stock = coalesce(stock,0) + p_cantidad where id = p_producto_id;
    insert into public.crm_inventory_movements(producto_id,lote_id,tipo,cantidad,motivo,usuario_id)
      values (p_producto_id,v_lote_id,'entrada',p_cantidad,p_motivo,auth.uid());
  else
    select id into v_lote_id from public.crm_inventory_batches
      where id = p_lote_id and producto_id = p_producto_id for update;
    if v_lote_id is null then raise exception 'Selecciona un lote válido.'; end if;
    update public.crm_inventory_batches set stock_actual = stock_actual - p_cantidad
      where id = v_lote_id and stock_actual >= p_cantidad;
    if not found then raise exception 'El lote no tiene suficiente existencia.'; end if;
    update public.productos set stock = coalesce(stock,0) - p_cantidad where id = p_producto_id and coalesce(stock,0) >= p_cantidad;
    if not found then raise exception 'La existencia total no alcanza para la salida.'; end if;
    insert into public.crm_inventory_movements(producto_id,lote_id,tipo,cantidad,motivo,usuario_id)
      values (p_producto_id,v_lote_id,'salida',p_cantidad,p_motivo,auth.uid());
  end if;
  return v_lote_id;
end $$;
revoke all on function public.crm_registrar_movimiento_lote(bigint,uuid,text,numeric,text,text,date,numeric) from public;
grant execute on function public.crm_registrar_movimiento_lote(bigint,uuid,text,numeric,text,text,date,numeric) to authenticated;

create or replace function public.crm_registrar_atencion_completa(p_data jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_id uuid := gen_random_uuid();
  v_owner bigint := (p_data->>'propietario_id')::bigint;
  v_pet bigint := (p_data->>'mascota_id')::bigint;
  v_appointment uuid := nullif(p_data->>'cita_id','')::uuid;
  v_event jsonb;
  v_item jsonb;
  v_product bigint;
  v_batch uuid;
  v_qty numeric;
  v_total numeric := greatest(coalesce((p_data->>'total')::numeric,0),0);
  v_paid numeric := greatest(coalesce((p_data->>'pagado')::numeric,0),0);
  v_date date := coalesce(nullif(p_data->>'fecha','')::date,current_date);
  v_reminder uuid;
  v_opp uuid;
  v_opp_status text;
  v_points integer := 0;
  v_owner_name text;
  v_pet_name text;
  v_service text := trim(coalesce(p_data->>'servicio',''));
begin
  if not exists (select 1 from public.profiles where id = auth.uid() and rol in ('admin','operador')) then
    raise exception 'No tienes permiso para registrar atenciones.';
  end if;
  if v_service = '' or trim(coalesce(p_data->>'veterinario','')) = '' then
    raise exception 'El servicio y el veterinario son obligatorios.';
  end if;
  if v_total < 0 or v_paid > v_total then raise exception 'El pago no puede superar el total.'; end if;
  select o.nombre, m.nombre into v_owner_name, v_pet_name
    from public.mascotas m join public.propietarios o on o.id = m.propietario_id
    where m.id = v_pet and o.id = v_owner;
  if v_pet_name is null then raise exception 'La mascota no pertenece a ese propietario.'; end if;
  if nullif(p_data->>'peso_kg','') is not null and (p_data->>'peso_kg')::numeric <= 0 then
    raise exception 'El peso debe ser mayor que cero.';
  end if;

  insert into public.crm_atenciones
    (id,propietario_id,mascota_id,cita_id,fecha,veterinario,consultorio,servicio,motivo,hallazgos,peso_kg,
     vacuna_producto_id,vacuna_nombre,vacuna_dosis,vacuna_proxima,desparasitacion,total,pagado,metodo_pago,created_by)
  values
    (v_id,v_owner,v_pet,v_appointment,v_date::timestamptz,p_data->>'veterinario',nullif(p_data->>'consultorio',''),
     v_service,nullif(p_data->>'motivo',''),nullif(p_data->>'hallazgos',''),
      nullif(p_data->>'peso_kg','')::numeric,nullif(p_data->>'vacuna_producto_id','')::bigint,
     nullif(p_data->>'vacuna_nombre',''),nullif(p_data->>'vacuna_dosis',''),
     nullif(p_data->>'vacuna_proxima','')::date,nullif(p_data->>'desparasitacion',''),
     v_total,v_paid,nullif(p_data->>'metodo_pago',''),auth.uid());

  for v_item in select value from jsonb_array_elements(coalesce(p_data->'insumos','[]'::jsonb)) loop
    v_product := (v_item->>'producto_id')::bigint;
    v_batch := (v_item->>'lote_id')::uuid;
    v_qty := (v_item->>'cantidad')::numeric;
    if v_qty <= 0 then raise exception 'La cantidad de cada insumo debe ser mayor que cero.'; end if;
    update public.crm_inventory_batches
      set stock_actual = stock_actual - v_qty
      where id = v_batch and producto_id = v_product and stock_actual >= v_qty;
    if not found then raise exception 'El lote indicado no tiene suficiente existencia.'; end if;
    update public.productos set stock = coalesce(stock,0) - v_qty
      where id = v_product and coalesce(stock,0) >= v_qty;
    if not found then raise exception 'El stock total del producto no alcanza.'; end if;
    insert into public.crm_inventory_movements
      (producto_id,lote_id,atencion_id,tipo,cantidad,motivo,usuario_id)
      values (v_product,v_batch,v_id,'uso_atencion',v_qty,'Insumo de atención ' || v_id::text,auth.uid());
  end loop;

  v_event := jsonb_build_object(
    'id',v_id,'kind',case when coalesce(p_data->>'vacuna_nombre','') <> '' then 'Vacuna' else v_service end,
    'name',coalesce(nullif(p_data->>'vacuna_nombre',''),v_service),'date',v_date,
    'notes',coalesce(p_data->>'hallazgos',''),'weightKg',nullif(p_data->>'peso_kg','')::numeric,
    'vaccineDose',nullif(p_data->>'vacuna_dosis',''),'nextDate',nullif(p_data->>'vacuna_proxima','')::date);
  update public.mascotas
    set peso_kg = coalesce(nullif(p_data->>'peso_kg','')::numeric,peso_kg),
        servicios = coalesce(servicios,'[]'::jsonb) || jsonb_build_array(v_event)
    where id = v_pet;

  if nullif(p_data->>'vacuna_proxima','') is not null then
    v_reminder := gen_random_uuid();
    insert into public.crm_records(collection,record_id,payload,updated_at)
    values ('reminders',v_reminder,jsonb_build_object(
      'id',v_reminder,'clientId',v_owner,'petId',v_pet,'petName',v_pet_name,'type','Próxima vacuna',
      'date',(p_data->>'vacuna_proxima')::date,'note','Aplicar siguiente dosis: ' || coalesce(p_data->>'vacuna_nombre','vacuna'),
      'message','Recordatorio de vacuna para ' || v_pet_name,'status','Pendiente','createdAt',now()),now())
    on conflict (collection,record_id) do update set payload=excluded.payload,updated_at=excluded.updated_at;
  end if;

  if v_appointment is not null then
    update public.crm_appointments set status='Atendida',updated_at=now() where id=v_appointment;
  end if;

  select record_id,payload->>'status' into v_opp,v_opp_status from public.crm_records
    where collection='opportunities' and payload->>'clientId'=v_owner::text
      and coalesce(payload->>'status','') not in ('Ganado','Perdido') limit 1;
  if v_opp is null then
    v_opp := gen_random_uuid();
    insert into public.crm_records(collection,record_id,payload,updated_at)
      values ('opportunities',v_opp,jsonb_build_object(
        'id',v_opp,'clientId',v_owner,'clientName',v_owner_name,'title',v_service,'amount',v_total,
        'status','Atención','note','Atención registrada ' || v_date::text),now());
  else
    update public.crm_records set payload=jsonb_set(payload,'{status}',to_jsonb(case when v_opp_status in ('Atención','Recurrencia') then 'Recurrencia' else 'Atención' end),true),updated_at=now()
      where collection='opportunities' and record_id=v_opp;
  end if;

  insert into public.transacciones
    (fecha,propietario_id,mascota_id,producto_id,cantidad,monto,metodo_pago,estado,tipo,detalle,categoria,responsable)
  values
    (v_date,v_owner,v_pet,nullif(p_data->>'vacuna_producto_id','')::bigint,1,v_total,
     nullif(p_data->>'metodo_pago',''),case when v_paid=v_total then 'Pagado' when v_paid>0 then 'Parcial' else 'Pendiente' end,
     'venta',jsonb_build_object('id',v_id,'date',v_date,'clientId',v_owner,'petId',v_pet,
       'description',v_service || case when coalesce(p_data->>'vacuna_nombre','')<>'' then ' · ' || p_data->>'vacuna_nombre' else '' end,
       'total',v_total,'paid',v_paid,'balance',v_total-v_paid,
       'status',case when v_paid=v_total then 'Pagado' when v_paid>0 then 'Parcial' else 'Pendiente' end,
       'method',nullif(p_data->>'metodo_pago',''),
       'payments',case when v_paid>0 then jsonb_build_array(jsonb_build_object('date',v_date,'amount',v_paid,'method',p_data->>'metodo_pago')) else '[]'::jsonb end,
       'attentionId',v_id,'productId',nullif(p_data->>'vacuna_producto_id',''),
       'quantity',case when nullif(p_data->>'vacuna_producto_id','') is null then 0 else 1 end),
     'Atención',p_data->>'veterinario');
  v_points := floor(v_paid / 10);
  if v_points > 0 then
    insert into public.crm_loyalty_accounts(propietario_id,puntos,updated_at)
      values (v_owner,v_points,now())
      on conflict (propietario_id) do update set puntos=public.crm_loyalty_accounts.puntos+excluded.puntos,updated_at=now();
    insert into public.crm_loyalty_movements(propietario_id,atencion_id,tipo,puntos,motivo,created_by)
      values (v_owner,v_id,'Acumulación',v_points,'Atención cobrada: 1 punto por cada S/ 10 pagados',auth.uid());
  end if;
  return jsonb_build_object('id',v_id,'propietario',v_owner_name,'mascota',v_pet_name,'atencion_id',v_id,'puntos_ganados',v_points);
end $$;
revoke all on function public.crm_registrar_atencion_completa(jsonb) from public;
grant execute on function public.crm_registrar_atencion_completa(jsonb) to authenticated;

create or replace function public.crm_aprobar_campana(p_id uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from public.profiles where id=auth.uid() and rol in ('admin','operador')) then
    raise exception 'La aprobación requiere un responsable autorizado.';
  end if;
  update public.crm_campanas set estado='Aprobada',aprobada_por=auth.uid(),aprobada_en=now()
    where id=p_id and estado='Borrador';
  if not found then raise exception 'La campaña no existe o ya fue aprobada.'; end if;
end $$;
revoke all on function public.crm_aprobar_campana(uuid) from public;
grant execute on function public.crm_aprobar_campana(uuid) to authenticated;

drop function if exists public.crm_simular_campana(uuid,uuid[]);
create or replace function public.crm_simular_campana(p_id uuid,p_contactos bigint[])
returns jsonb language plpgsql security definer set search_path = public as $$
declare v_campaign public.crm_campanas%rowtype; v_count integer; v_responses integer; v_conversions integer; v_cost numeric; v_return numeric;
begin
  if not exists (select 1 from public.profiles where id=auth.uid() and rol in ('admin','operador')) then
    raise exception 'La simulación requiere un responsable autorizado.';
  end if;
  select * into v_campaign from public.crm_campanas where id=p_id and estado='Aprobada' for update;
  if not found then raise exception 'Primero debe aprobarse la campaña una persona responsable.'; end if;
  select count(*) into v_count from public.propietarios o
  where o.id=any(coalesce(p_contactos,'{}'::bigint[]))
    and coalesce(o.consentimiento_comercial,false)=true
    and (
      (v_campaign.canal='WhatsApp' and coalesce(o.consentimiento_canal,'') ilike '%whatsapp%')
      or (v_campaign.canal='Correo electrónico' and coalesce(o.consentimiento_canal,'') ilike '%correo%')
      or (v_campaign.canal='Llamada' and coalesce(o.consentimiento_canal,'') ilike '%llamada%')
    );
  v_responses := floor(v_count * 0.18);
  v_conversions := floor(v_count * 0.06);
  v_cost := coalesce(v_campaign.presupuesto,0);
  v_return := case when v_cost > 0 then round(((v_conversions * v_campaign.valor_conversion - v_cost) / v_cost) * 100,2) else 0 end;
  update public.crm_campanas set estado='Simulada',alcance_simulado=v_count,
    respuestas_simuladas=v_responses,conversiones_simuladas=v_conversions,
    costo_simulado=v_cost,retorno_simulado=v_return,es_simulacion=true
    where id=p_id;
  return jsonb_build_object('alcance',v_count,'respuestas',v_responses,'conversiones',v_conversions,'costo',v_cost,'retorno',v_return,'es_simulacion',true);
end $$;
revoke all on function public.crm_simular_campana(uuid,bigint[]) from public;
grant execute on function public.crm_simular_campana(uuid,bigint[]) to authenticated;

create or replace function public.crm_aplicar_compromiso(p_id uuid,p_monto numeric)
returns void language plpgsql security definer set search_path = public as $$
declare v_row public.crm_compromisos_financieros%rowtype; v_new_paid numeric; v_type text; v_tx uuid := gen_random_uuid();
begin
  if not exists (select 1 from public.profiles where id=auth.uid() and rol in ('admin','operador')) then
    raise exception 'No tienes permiso para aplicar pagos o cobros.';
  end if;
  if p_monto is null or p_monto <= 0 then raise exception 'El monto debe ser mayor que cero.'; end if;
  select * into v_row from public.crm_compromisos_financieros where id=p_id for update;
  if not found then raise exception 'No se encontró el compromiso.'; end if;
  v_new_paid := coalesce(v_row.pagado,0) + p_monto;
  if v_new_paid > v_row.monto then raise exception 'El monto excede el saldo pendiente.'; end if;
  update public.crm_compromisos_financieros set pagado=v_new_paid,
    estado=case when v_new_paid >= monto then 'Pagado' else 'Parcial' end where id=p_id;
  v_type := case when v_row.tipo='Por cobrar' then 'venta' else 'egreso' end;
  insert into public.transacciones
    (fecha,propietario_id,mascota_id,producto_id,cantidad,monto,metodo_pago,estado,tipo,detalle,categoria,responsable)
  values
    (current_date,null,null,null,1,p_monto,'Registro de compromiso','Pagado',v_type,
     jsonb_build_object('id',v_tx,'date',current_date,'description',v_row.concepto || ' · ' || v_row.tipo,
       'amount',p_monto,'total',p_monto,'paid',p_monto,'status','Pagado','method','Registro de compromiso',
       'category',coalesce(v_row.linea,v_row.tipo),'responsible',v_row.tercero),
     coalesce(v_row.linea,v_row.tipo),v_row.tercero);
end $$;
revoke all on function public.crm_aplicar_compromiso(uuid,numeric) from public;
grant execute on function public.crm_aplicar_compromiso(uuid,numeric) to authenticated;

drop function if exists public.crm_canjar_puntos(uuid,integer,text);
create or replace function public.crm_canjar_puntos(p_propietario_id bigint,p_puntos integer,p_motivo text)
returns integer language plpgsql security definer set search_path = public as $$
declare v_balance integer;
begin
  if not exists (select 1 from public.profiles where id=auth.uid() and rol in ('admin','operador')) then
    raise exception 'No tienes permiso para canjear puntos.';
  end if;
  if p_puntos is null or p_puntos < 1 or coalesce(trim(p_motivo),'')='' then
    raise exception 'Indica puntos y motivo del canje.';
  end if;
  select puntos into v_balance from public.crm_loyalty_accounts where propietario_id=p_propietario_id for update;
  if not found or v_balance < p_puntos then raise exception 'El saldo de puntos no alcanza.'; end if;
  update public.crm_loyalty_accounts set puntos=puntos-p_puntos,updated_at=now() where propietario_id=p_propietario_id;
  insert into public.crm_loyalty_movements(propietario_id,tipo,puntos,motivo,created_by)
    values (p_propietario_id,'Canje',p_puntos,trim(p_motivo),auth.uid());
  return v_balance-p_puntos;
end $$;
revoke all on function public.crm_canjar_puntos(bigint,integer,text) from public;
grant execute on function public.crm_canjar_puntos(bigint,integer,text) to authenticated;

-- Fecha límite de reclamo: se calcula en días hábiles, excluyendo fines de semana.
create or replace function public.crm_fecha_limite_habil(p_fecha date,p_dias integer)
returns date language plpgsql immutable as $$
declare v_date date := p_fecha; v_count integer := 0;
begin
  if p_dias < 1 or p_dias > 15 then raise exception 'El plazo debe ser de 1 a 15 días hábiles.'; end if;
  while v_count < p_dias loop
    v_date := v_date + 1;
    if extract(isodow from v_date) < 6 then v_count := v_count + 1; end if;
  end loop;
  return v_date;
end $$;

-- Publicación en tiempo real para que las pantallas abiertas en otros equipos se actualicen.
do $$
declare v_table text;
begin
  foreach v_table in array array[
    'crm_atenciones','crm_inventory_batches','crm_inventory_movements','crm_reclamos',
    'crm_campanas','crm_compromisos_financieros','crm_loyalty_accounts','crm_loyalty_movements',
    'crm_appointments','crm_records','transacciones','productos','mascotas','propietarios','proveedores'
  ] loop
    if not exists (
      select 1 from pg_publication_tables
      where pubname='supabase_realtime' and schemaname='public' and tablename=v_table
    ) then
      execute format('alter publication supabase_realtime add table public.%I',v_table);
    end if;
  end loop;
end $$;

