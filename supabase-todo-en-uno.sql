-- ANDARA CLÍNICA · SQL TODO EN UNO
-- Ejecutar completo en Supabase > SQL Editor.
-- CRM, agenda, inventario, finanzas, reclamos, pagos, farmacia y datos DEMO.
-- Ajustado al esquema existente: IDs de propietarios, mascotas, proveedores, productos y transacciones son BIGINT.
-- Requiere las tablas base del CRM de ANDARA en este proyecto Supabase.
-- No contiene contraseñas, claves privadas ni tokens.


-- =====================================================================
-- Archivo incluido: supabase-complement.sql
-- =====================================================================
-- ANDARA CRM: ejecutar una vez en Supabase > SQL Editor antes del despliegue.
-- Conserva las tablas existentes y agrega los campos/tablas que usa el CRM completo.

create extension if not exists pgcrypto;
grant usage on schema public to anon, authenticated;
grant select on public.profiles to authenticated;
grant select, insert, update on public.propietarios, public.mascotas, public.proveedores, public.productos, public.transacciones to authenticated;

alter table public.proveedores
  add column if not exists telefono text,
  add column if not exists correo text,
  add column if not exists direccion text;

alter table public.propietarios
  add column if not exists documento_tipo text,
  add column if not exists documento_numero text,
  add column if not exists notas text,
  add column if not exists preferencias jsonb not null default '{}'::jsonb;

alter table public.mascotas
  add column if not exists foto_data text,
  add column if not exists alergias text,
  add column if not exists tratamientos text,
  add column if not exists observaciones text,
  add column if not exists esterilizada text,
  add column if not exists calificacion smallint,
  add column if not exists servicios jsonb not null default '[]'::jsonb;

alter table public.productos
  add column if not exists movimientos jsonb not null default '[]'::jsonb;

alter table public.transacciones
  add column if not exists tipo text,
  add column if not exists detalle jsonb not null default '{}'::jsonb,
  add column if not exists categoria text,
  add column if not exists responsable text;

create table if not exists public.crm_records (
  collection text not null,
  record_id uuid not null,
  payload jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now(),
  primary key (collection, record_id)
);
alter table public.crm_records enable row level security;
grant select, insert, update, delete on public.crm_records to authenticated;

drop policy if exists crm_records_staff_read on public.crm_records;
create policy crm_records_staff_read on public.crm_records
  for select to authenticated
  using (exists (select 1 from public.profiles p where p.id = auth.uid() and p.rol in ('admin','operador','jurado')));
drop policy if exists crm_records_staff_write on public.crm_records;
create policy crm_records_staff_write on public.crm_records
  for insert to authenticated
  with check (exists (select 1 from public.profiles p where p.id = auth.uid() and p.rol in ('admin','operador')));
drop policy if exists crm_records_staff_update on public.crm_records;
create policy crm_records_staff_update on public.crm_records
  for update to authenticated
  using (exists (select 1 from public.profiles p where p.id = auth.uid() and p.rol in ('admin','operador')))
  with check (exists (select 1 from public.profiles p where p.id = auth.uid() and p.rol in ('admin','operador')));
drop policy if exists crm_records_admin_delete on public.crm_records;
create policy crm_records_admin_delete on public.crm_records
  for delete to authenticated
  using (exists (select 1 from public.profiles p where p.id = auth.uid() and p.rol = 'admin'));

create table if not exists public.crm_appointments (
  id uuid primary key default gen_random_uuid(),
  code text not null unique,
  client_id bigint,
  pet_id bigint,
  owner_name text not null,
  document_type text,
  document_number text,
  phone text not null,
  pet_name text not null,
  species text,
  breed text,
  sex text,
  reason text not null,
  specialty text not null,
  date date not null,
  time text not null,
  status text not null default 'Pendiente de confirmación',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
-- Corrige referencias UUID de una ejecución anterior fallida; los IDs base son BIGINT.
do $$
declare v_client_type text; v_pet_type text;
begin
  select data_type into v_client_type from information_schema.columns
    where table_schema='public' and table_name='crm_appointments' and column_name='client_id';
  select data_type into v_pet_type from information_schema.columns
    where table_schema='public' and table_name='crm_appointments' and column_name='pet_id';
  if v_client_type='uuid' then
    update public.crm_appointments set client_id=null;
    alter table public.crm_appointments alter column client_id type bigint using null::bigint;
  end if;
  if v_pet_type='uuid' then
    update public.crm_appointments set pet_id=null;
    alter table public.crm_appointments alter column pet_id type bigint using null::bigint;
  end if;
end $$;
alter table public.crm_appointments enable row level security;
grant select, update, delete on public.crm_appointments to authenticated;
create unique index if not exists crm_appointments_one_open_slot
  on public.crm_appointments (specialty, date, time) where status <> 'Cancelada';
drop policy if exists crm_appointments_staff_read on public.crm_appointments;
create policy crm_appointments_staff_read on public.crm_appointments
  for select to authenticated
  using (exists (select 1 from public.profiles p where p.id = auth.uid() and p.rol in ('admin','operador','jurado')));
drop policy if exists crm_appointments_staff_update on public.crm_appointments;
create policy crm_appointments_staff_update on public.crm_appointments
  for update to authenticated
  using (exists (select 1 from public.profiles p where p.id = auth.uid() and p.rol in ('admin','operador')))
  with check (exists (select 1 from public.profiles p where p.id = auth.uid() and p.rol in ('admin','operador')));
drop policy if exists crm_appointments_admin_delete on public.crm_appointments;
create policy crm_appointments_admin_delete on public.crm_appointments
  for delete to authenticated
  using (exists (select 1 from public.profiles p where p.id = auth.uid() and p.rol = 'admin'));

create table if not exists public.crm_public_settings (
  id integer primary key default 1 check (id = 1),
  specialty_hours jsonb not null default '{}'::jsonb,
  schedule_poster text not null default '',
  updated_at timestamptz not null default now()
);
alter table public.crm_public_settings enable row level security;
grant select on public.crm_public_settings to anon, authenticated;
grant insert, update, delete on public.crm_public_settings to authenticated;
drop policy if exists crm_public_settings_read on public.crm_public_settings;
create policy crm_public_settings_read on public.crm_public_settings
  for select to anon, authenticated using (true);
drop policy if exists crm_public_settings_staff_write on public.crm_public_settings;
drop policy if exists crm_public_settings_staff_insert on public.crm_public_settings;
create policy crm_public_settings_staff_insert on public.crm_public_settings
  for insert to authenticated
  with check (exists (select 1 from public.profiles p where p.id = auth.uid() and p.rol in ('admin','operador')));
drop policy if exists crm_public_settings_staff_update on public.crm_public_settings;
create policy crm_public_settings_staff_update on public.crm_public_settings
  for update to authenticated
  using (exists (select 1 from public.profiles p where p.id = auth.uid() and p.rol in ('admin','operador')))
  with check (exists (select 1 from public.profiles p where p.id = auth.uid() and p.rol in ('admin','operador')));
drop policy if exists crm_public_settings_admin_delete on public.crm_public_settings;
create policy crm_public_settings_admin_delete on public.crm_public_settings
  for delete to authenticated
  using (exists (select 1 from public.profiles p where p.id = auth.uid() and p.rol = 'admin'));

drop function if exists public.registrar_familia_publica(jsonb,jsonb);
create or replace function public.registrar_familia_publica(p_owner jsonb, p_pets jsonb)
returns bigint language plpgsql security definer set search_path = public as $$
declare v_owner_id bigint; v_pet jsonb;
begin
  if coalesce(trim(p_owner->>'nombre'), '') = '' or coalesce(trim(p_owner->>'celular'), '') !~ '^9[0-9]{8}$' then
    raise exception 'Revisa el nombre y el celular de 9 dígitos.';
  end if;
  if jsonb_array_length(coalesce(p_pets,'[]'::jsonb)) > 10 then raise exception 'Puedes registrar hasta 10 mascotas por envío.'; end if;
  insert into public.propietarios (nombre, celular, correo, consentimiento_comercial, consentimiento_fecha, consentimiento_canal, consentimiento_finalidad, documento_tipo, documento_numero, notas, preferencias)
  values (p_owner->>'nombre', p_owner->>'celular', nullif(p_owner->>'correo',''), coalesce((p_owner->>'consentimiento_comercial')::boolean,false), nullif(p_owner->>'consentimiento_fecha','')::timestamptz, nullif(p_owner->>'consentimiento_canal',''), nullif(p_owner->>'consentimiento_finalidad',''), nullif(p_owner->>'documento_tipo',''), nullif(p_owner->>'documento_numero',''), nullif(p_owner->>'notas',''), coalesce(p_owner->'preferencias','{}'::jsonb))
  returning id into v_owner_id;
  for v_pet in select value from jsonb_array_elements(coalesce(p_pets,'[]'::jsonb)) loop
    if coalesce(trim(v_pet->>'nombre'),'') = '' then raise exception 'Cada mascota debe tener nombre.'; end if;
    insert into public.mascotas (propietario_id,nombre,especie,raza,sexo,fecha_nacimiento,peso_kg,antecedentes,foto_data,alergias,tratamientos,observaciones,esterilizada,calificacion,servicios)
    values (v_owner_id,v_pet->>'nombre',v_pet->>'especie',v_pet->>'raza',v_pet->>'sexo',nullif(v_pet->>'fecha_nacimiento','')::date,nullif(v_pet->>'peso_kg','')::numeric,v_pet->>'antecedentes',nullif(v_pet->>'foto_data',''),nullif(v_pet->>'alergias',''),nullif(v_pet->>'tratamientos',''),nullif(v_pet->>'observaciones',''),nullif(v_pet->>'esterilizada',''),nullif(v_pet->>'calificacion','')::smallint,coalesce(v_pet->'servicios','[]'::jsonb));
  end loop;
  return v_owner_id;
end; $$;
revoke all on function public.registrar_familia_publica(jsonb,jsonb) from public;
grant execute on function public.registrar_familia_publica(jsonb,jsonb) to anon, authenticated;

create or replace function public.horarios_ocupados_publico(p_specialty text, p_date date)
returns text[] language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(time), '{}'::text[]) from public.crm_appointments
  where specialty=p_specialty and date=p_date and status <> 'Cancelada';
$$;
revoke all on function public.horarios_ocupados_publico(text,date) from public;
grant execute on function public.horarios_ocupados_publico(text,date) to anon, authenticated;

create or replace function public.disponibilidad_publica(p_specialty text, p_start date, p_end date)
returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_object_agg(day_key, slots), '{}'::jsonb)
  from (
    select date::text as day_key, to_jsonb(array_agg(time)) as slots
    from public.crm_appointments
    where specialty=p_specialty and date between p_start and p_end and status <> 'Cancelada'
    group by date
  ) days;
$$;
revoke all on function public.disponibilidad_publica(text,date,date) from public;
grant execute on function public.disponibilidad_publica(text,date,date) to anon, authenticated;

create or replace function public.crear_cita_publica(p_request jsonb)
returns text language plpgsql security definer set search_path = public as $$
declare v_code text; v_id uuid := gen_random_uuid();
begin
  if coalesce(trim(p_request->>'owner_name'),'')='' or coalesce(trim(p_request->>'phone'),'') !~ '^(\+?51)?9[0-9]{8}$' then
    raise exception 'Revisa el nombre y el celular de 9 dígitos.';
  end if;
  if exists (select 1 from public.crm_appointments where specialty=p_request->>'specialty' and date=(p_request->>'date')::date and time=p_request->>'time' and status <> 'Cancelada') then
    raise exception 'Ese horario acaba de ocuparse. Elige otro horario.';
  end if;
  v_code := 'AND-' || to_char(now(),'YYMMDD') || '-' || upper(substr(replace(v_id::text,'-',''),1,6));
  insert into public.crm_appointments (id,code,owner_name,document_type,document_number,phone,pet_name,species,breed,sex,reason,specialty,date,time)
  values (v_id,v_code,p_request->>'owner_name',p_request->>'document_type',p_request->>'document_number',p_request->>'phone',p_request->>'pet_name',p_request->>'species',p_request->>'breed',p_request->>'sex',p_request->>'reason',p_request->>'specialty',(p_request->>'date')::date,p_request->>'time');
  return v_code;
exception when unique_violation then
  raise exception 'Ese horario acaba de ocuparse. Elige otro horario.';
end; $$;
revoke all on function public.crear_cita_publica(jsonb) from public;
grant execute on function public.crear_cita_publica(jsonb) to anon, authenticated;



-- =====================================================================
-- Archivo incluido: supabase-advanced.sql
-- =====================================================================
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




-- =====================================================================
-- Archivo incluido: supabase-petshop.sql
-- =====================================================================
-- ANDARA Pet Shop: ejecutar en Supabase después de supabase-complement.sql
-- y supabase-advanced.sql. No requiere claves privadas en el sitio.

create extension if not exists pgcrypto;

create table if not exists public.petshop_catalog (
  sku text primary key,
  nombre text not null,
  precio numeric(10,2) not null check (precio >= 0),
  imagen text not null,
  activo boolean not null default true,
  tipo_producto text not null default 'petshop' check (tipo_producto in ('petshop','farmacia')),
  categoria text not null default 'Accesorios',
  descripcion text not null default '',
  es_demo boolean not null default false,
  updated_at timestamptz not null default now()
);
alter table public.petshop_catalog
  add column if not exists tipo_producto text not null default 'petshop',
  add column if not exists categoria text not null default 'Accesorios',
  add column if not exists descripcion text not null default '',
  add column if not exists es_demo boolean not null default false;
alter table public.petshop_catalog enable row level security;
grant select on public.petshop_catalog to anon, authenticated;
drop policy if exists petshop_catalog_public_read on public.petshop_catalog;
create policy petshop_catalog_public_read on public.petshop_catalog
  for select to anon, authenticated using (activo);
drop policy if exists petshop_catalog_staff_read on public.petshop_catalog;
create policy petshop_catalog_staff_read on public.petshop_catalog
  for select to authenticated using (exists (
    select 1 from public.profiles p where p.id=auth.uid() and p.rol in ('admin','operador')
  ));
grant insert, update, delete on public.petshop_catalog to authenticated;
drop policy if exists petshop_catalog_staff_write on public.petshop_catalog;
create policy petshop_catalog_staff_write on public.petshop_catalog
  for all to authenticated
  using (exists (select 1 from public.profiles p where p.id=auth.uid() and p.rol in ('admin','operador')))
  with check (exists (select 1 from public.profiles p where p.id=auth.uid() and p.rol in ('admin','operador')));

insert into public.petshop_catalog(sku,nombre,precio,imagen,tipo_producto,categoria,descripcion,es_demo) values
 ('cuerda','Set de juguetes de cuerda para perros',26.90,'tienda-set-juguetes-cuerda.jpg','petshop','Juguetes','Set de juguetes para perros.',false),
 ('disco','Disco interactivo para perros',21.90,'tienda-disco-interactivo.jpg','petshop','Juguetes','Disco interactivo para juegos al aire libre.',false),
 ('lickmat','Lick Mat – Plato interactivo',27.00,'tienda-lick-mat.jpg','petshop','Alimentación','Plato interactivo para perros y gatos.',false),
 ('collar','Collar para gato – Talla XS',11.90,'tienda-collar-gato-xs.jpg','petshop','Accesorios','Collar para gato talla XS.',false),
 ('bandana','Bandana ANDARA para perros',16.90,'tienda-bandana-andara.jpg','petshop','Accesorios','Bandana para perros.',false),
 ('arnes','Arnés acolchado ANDARA',51.90,'tienda-arnes-acolchado.jpg','petshop','Accesorios','Arnés acolchado.',false),
 ('farm-demo-higiene','Shampoo suave para mascotas · DEMO',0,'farmacia-producto-demo.svg','farmacia','Higiene','Artículo de muestra. Reemplaza nombre, descripción, precio e imagen antes de ofrecerlo.',true),
 ('farm-demo-cuidado','Cepillo de cuidado para mascotas · DEMO',0,'farmacia-producto-demo.svg','farmacia','Cuidado','Artículo de muestra. Reemplaza nombre, descripción, precio e imagen antes de ofrecerlo.',true),
 ('farm-demo-dental','Kit de higiene dental para mascotas · DEMO',0,'farmacia-producto-demo.svg','farmacia','Higiene','Artículo de muestra. Reemplaza nombre, descripción, precio e imagen antes de ofrecerlo.',true)
on conflict (sku) do nothing;

create table if not exists public.petshop_orders (
  id uuid primary key default gen_random_uuid(),
  codigo text not null unique,
  idempotencia uuid not null unique,
  nombres text not null,
  apellidos text not null,
  dni text not null check (dni ~ '^[0-9]{8}$'),
  celular text not null check (celular ~ '^9[0-9]{8}$'),
  correo text not null,
  departamento text not null,
  provincia text not null,
  distrito text not null,
  direccion text not null,
  referencia text not null default '',
  privacidad_aceptada boolean not null check (privacidad_aceptada),
  privacidad_fecha timestamptz not null default now(),
  metodo_pago text not null check (metodo_pago in ('Yape','Transferencia BCP')),
  total numeric(10,2) not null check (total > 0),
  estado text not null default 'Pendiente de evidencia'
    check (estado in ('Pendiente de evidencia','Pendiente de verificación de pago','Pago verificado','En preparación','Enviado','Entregado','Cancelado')),
  comprobante_ruta text,
  comprobante_nombre text,
  comprobante_tipo text,
  comprobante_bytes integer,
  confirmacion_correo_estado text not null default 'Pendiente de configuración',
  confirmacion_correo_fecha timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists petshop_orders_created_idx on public.petshop_orders(created_at desc);
create index if not exists petshop_orders_estado_idx on public.petshop_orders(estado);
create index if not exists petshop_orders_dni_idx on public.petshop_orders(dni);
create index if not exists petshop_orders_correo_idx on public.petshop_orders(correo);
alter table public.petshop_orders enable row level security;
grant select on public.petshop_orders to authenticated;
drop policy if exists petshop_orders_staff_read on public.petshop_orders;
create policy petshop_orders_staff_read on public.petshop_orders
  for select to authenticated using (exists (
    select 1 from public.profiles p where p.id=auth.uid() and p.rol in ('admin','operador')
  ));

create table if not exists public.petshop_order_items (
  id uuid primary key default gen_random_uuid(),
  pedido_id uuid not null references public.petshop_orders(id) on delete cascade,
  sku text not null,
  nombre text not null,
  imagen text not null,
  precio_unitario numeric(10,2) not null check (precio_unitario >= 0),
  cantidad integer not null check (cantidad between 1 and 20),
  subtotal numeric(10,2) not null check (subtotal >= 0),
  created_at timestamptz not null default now()
);
create index if not exists petshop_order_items_order_idx on public.petshop_order_items(pedido_id);
alter table public.petshop_order_items enable row level security;
grant select on public.petshop_order_items to authenticated;
drop policy if exists petshop_order_items_staff_read on public.petshop_order_items;
create policy petshop_order_items_staff_read on public.petshop_order_items
  for select to authenticated using (exists (
    select 1 from public.profiles p where p.id=auth.uid() and p.rol in ('admin','operador')
  ));

create table if not exists public.petshop_order_status_history (
  id uuid primary key default gen_random_uuid(),
  pedido_id uuid not null references public.petshop_orders(id) on delete cascade,
  estado_anterior text,
  estado_nuevo text not null,
  nota text not null default '',
  cambiado_por uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now()
);
alter table public.petshop_order_status_history enable row level security;
grant select on public.petshop_order_status_history to authenticated;
drop policy if exists petshop_order_status_staff_read on public.petshop_order_status_history;
create policy petshop_order_status_staff_read on public.petshop_order_status_history
  for select to authenticated using (exists (
    select 1 from public.profiles p where p.id=auth.uid() and p.rol in ('admin','operador')
  ));

-- Comprobantes en bucket privado: nadie anónimo puede leerlos.
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values ('petshop-payment-proofs','petshop-payment-proofs',false,5242880,array['image/jpeg','image/png','application/pdf'])
on conflict (id) do update set public=false,file_size_limit=5242880,allowed_mime_types=array['image/jpeg','image/png','application/pdf'];
drop policy if exists petshop_proof_public_upload on storage.objects;
create or replace function public.petshop_puede_subir_comprobante(p_pedido_id uuid)
returns boolean language sql stable security definer set search_path=public as $$
  select exists(select 1 from public.petshop_orders o
    where o.id=p_pedido_id and o.estado='Pendiente de evidencia' and o.comprobante_ruta is null)
$$;
revoke all on function public.petshop_puede_subir_comprobante(uuid) from public;
grant execute on function public.petshop_puede_subir_comprobante(uuid) to anon,authenticated;
create policy petshop_proof_public_upload on storage.objects
  for insert to anon with check (
    bucket_id='petshop-payment-proofs'
    and name ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/payment-proof$'
    and public.petshop_puede_subir_comprobante(split_part(name,'/',1)::uuid)
  );
drop policy if exists petshop_proof_staff_read on storage.objects;
create policy petshop_proof_staff_read on storage.objects
  for select to authenticated using (
    bucket_id='petshop-payment-proofs'
    and exists (select 1 from public.profiles p where p.id=auth.uid() and p.rol in ('admin','operador'))
  );

create or replace function public.petshop_crear_pedido(p_datos jsonb,p_items jsonb,p_idempotencia uuid)
returns jsonb language plpgsql security definer set search_path=public,storage as $$
declare
  v_order public.petshop_orders%rowtype;
  v_item jsonb;
  v_product public.petshop_catalog%rowtype;
  v_qty integer;
  v_total numeric(10,2):=0;
  v_id uuid:=gen_random_uuid();
  v_code text;
  v_inserted boolean:=false;
begin
  if p_idempotencia is null then raise exception 'No se pudo validar esta compra. Vuelve a intentarlo.'; end if;
  if coalesce(trim(p_datos->>'firstName'),'')='' or coalesce(trim(p_datos->>'lastName'),'')='' then raise exception 'Escribe tu nombre y apellidos.'; end if;
  if coalesce(trim(p_datos->>'dni'),'') !~ '^[0-9]{8}$' then raise exception 'El DNI debe tener exactamente 8 dígitos.'; end if;
  if coalesce(regexp_replace(p_datos->>'phone','[^0-9]','','g'),'') !~ '^9[0-9]{8}$' then raise exception 'El celular debe tener 9 dígitos e iniciar con 9.'; end if;
  if coalesce(trim(p_datos->>'email'),'') !~* '^[A-Z0-9._%+-]+@[A-Z0-9.-]+[.][A-Z]{2,}$' then raise exception 'Escribe un correo electrónico válido.'; end if;
  if coalesce(trim(p_datos->>'department'),'')='' or coalesce(trim(p_datos->>'province'),'')='' or coalesce(trim(p_datos->>'district'),'')='' or coalesce(trim(p_datos->>'address'),'')='' then raise exception 'Completa todos los datos de envío.'; end if;
  if coalesce((p_datos->>'privacyAccepted')::boolean,false) is not true then raise exception 'Debes aceptar la política de privacidad.'; end if;
  if p_datos->>'paymentMethod' not in ('Yape','Transferencia BCP') then raise exception 'Selecciona Yape o transferencia BCP.'; end if;
  if jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)<1 or jsonb_array_length(p_items)>20 then raise exception 'El carrito está vacío o tiene demasiados productos.'; end if;

  for v_item in select value from jsonb_array_elements(p_items) loop
    v_qty:=coalesce((v_item->>'quantity')::integer,0);
    if v_qty<1 or v_qty>20 then raise exception 'Revisa las cantidades del carrito.'; end if;
    select * into v_product from public.petshop_catalog where sku=v_item->>'sku' and activo=true and es_demo=false;
    if not found then raise exception 'Un producto ya no está disponible o sigue marcado como DEMO. Actualiza la tienda.'; end if;
    v_total:=v_total+(v_product.precio*v_qty);
  end loop;
  if v_total<=0 then raise exception 'El total de la compra no es válido.'; end if;

  v_code:='AND-'||to_char(now(),'YYMMDD')||'-'||upper(substr(replace(v_id::text,'-',''),1,6));
  insert into public.petshop_orders(id,codigo,idempotencia,nombres,apellidos,dni,celular,correo,departamento,provincia,distrito,direccion,referencia,privacidad_aceptada,metodo_pago,total,estado)
  values(v_id,v_code,p_idempotencia,trim(p_datos->>'firstName'),trim(p_datos->>'lastName'),trim(p_datos->>'dni'),regexp_replace(p_datos->>'phone','[^0-9]','','g'),lower(trim(p_datos->>'email')),trim(p_datos->>'department'),trim(p_datos->>'province'),trim(p_datos->>'district'),trim(p_datos->>'address'),coalesce(trim(p_datos->>'reference'),''),true,p_datos->>'paymentMethod',v_total,'Pendiente de evidencia')
  on conflict (idempotencia) do nothing;
  v_inserted:=found;
  if v_inserted then
    for v_item in select value from jsonb_array_elements(p_items) loop
      v_qty:=(v_item->>'quantity')::integer;
      select * into v_product from public.petshop_catalog where sku=v_item->>'sku' and activo=true and es_demo=false;
      insert into public.petshop_order_items(pedido_id,sku,nombre,imagen,precio_unitario,cantidad,subtotal)
      values(v_id,v_product.sku,v_product.nombre,v_product.imagen,v_product.precio,v_qty,v_product.precio*v_qty);
    end loop;
    insert into public.petshop_order_status_history(pedido_id,estado_nuevo,nota) values(v_id,'Pendiente de evidencia','Pedido recibido desde la tienda.');
    select * into v_order from public.petshop_orders where id=v_id;
  else
    select * into v_order from public.petshop_orders where idempotencia=p_idempotencia;
  end if;
  return jsonb_build_object('id',v_order.id,'codigo',v_order.codigo,'total',v_order.total,'estado',v_order.estado);
end $$;
revoke all on function public.petshop_crear_pedido(jsonb,jsonb,uuid) from public;
grant execute on function public.petshop_crear_pedido(jsonb,jsonb,uuid) to anon,authenticated;

create or replace function public.petshop_finalizar_pedido_publico(p_pedido_id uuid,p_nombre_archivo text,p_tipo_archivo text,p_tamano integer)
returns jsonb language plpgsql security definer set search_path=public,storage as $$
declare v_order public.petshop_orders%rowtype; v_path text;
begin
  if p_tipo_archivo not in ('image/jpeg','image/png','application/pdf') or p_tamano<1 or p_tamano>5242880 then raise exception 'El comprobante debe ser JPG, PNG o PDF de hasta 5 MB.'; end if;
  select * into v_order from public.petshop_orders where id=p_pedido_id for update;
  if not found then raise exception 'No encontramos el pedido.'; end if;
  if v_order.estado='Pendiente de verificación de pago' and v_order.comprobante_ruta is not null then
    return jsonb_build_object('id',v_order.id,'codigo',v_order.codigo,'estado',v_order.estado);
  end if;
  if v_order.estado<>'Pendiente de evidencia' then raise exception 'El pedido ya no admite comprobantes.'; end if;
  v_path:=p_pedido_id::text||'/payment-proof';
  if not exists(select 1 from storage.objects where bucket_id='petshop-payment-proofs' and name=v_path) then raise exception 'No se encontró el archivo del comprobante. Súbelo nuevamente.'; end if;
  update public.petshop_orders set comprobante_ruta=v_path,comprobante_nombre=left(regexp_replace(coalesce(p_nombre_archivo,'comprobante'),'[^A-Za-z0-9 ._-]','','g'),120),comprobante_tipo=p_tipo_archivo,comprobante_bytes=p_tamano,estado='Pendiente de verificación de pago',updated_at=now() where id=p_pedido_id returning * into v_order;
  insert into public.petshop_order_status_history(pedido_id,estado_anterior,estado_nuevo,nota) values(p_pedido_id,'Pendiente de evidencia','Pendiente de verificación de pago','Comprobante recibido.');
  return jsonb_build_object('id',v_order.id,'codigo',v_order.codigo,'total',v_order.total,'estado',v_order.estado);
end $$;
revoke all on function public.petshop_finalizar_pedido_publico(uuid,text,text,integer) from public;
grant execute on function public.petshop_finalizar_pedido_publico(uuid,text,text,integer) to anon,authenticated;

alter table public.transacciones add column if not exists petshop_pedido_id uuid references public.petshop_orders(id) on delete set null;
create unique index if not exists transacciones_petshop_pedido_unique on public.transacciones(petshop_pedido_id) where petshop_pedido_id is not null;

create or replace function public.petshop_actualizar_estado(p_pedido_id uuid,p_estado text,p_nota text default '')
returns void language plpgsql security definer set search_path=public as $$
declare v_order public.petshop_orders%rowtype; v_previous text;
begin
  if not exists(select 1 from public.profiles p where p.id=auth.uid() and p.rol in ('admin','operador')) then raise exception 'Solo el personal autorizado puede actualizar pedidos.'; end if;
  if p_estado not in ('Pago verificado','En preparación','Enviado','Entregado','Cancelado') then raise exception 'Estado de pedido no válido.'; end if;
  select * into v_order from public.petshop_orders where id=p_pedido_id for update;
  if not found then raise exception 'No encontramos el pedido.'; end if;
  v_previous:=v_order.estado;
  if not (
    (v_previous='Pendiente de verificación de pago' and p_estado in ('Pago verificado','Cancelado')) or
    (v_previous='Pago verificado' and p_estado in ('En preparación','Cancelado')) or
    (v_previous='En preparación' and p_estado in ('Enviado','Cancelado')) or
    (v_previous='Enviado' and p_estado='Entregado')
  ) then raise exception 'No se puede pasar de % a %.',v_previous,p_estado; end if;
  update public.petshop_orders set estado=p_estado,updated_at=now() where id=p_pedido_id;
  insert into public.petshop_order_status_history(pedido_id,estado_anterior,estado_nuevo,nota,cambiado_por) values(p_pedido_id,v_previous,p_estado,coalesce(p_nota,''),auth.uid());
  if p_estado='Pago verificado' then
    insert into public.transacciones(fecha,propietario_id,mascota_id,producto_id,cantidad,monto,metodo_pago,estado,tipo,detalle,categoria,responsable,petshop_pedido_id)
    values(current_date,null,null,null,1,v_order.total,v_order.metodo_pago,'Pagado','venta',jsonb_build_object('id',p_pedido_id,'codigo',v_order.codigo,'date',current_date,'description','Pedido Pet Shop '||v_order.codigo,'total',v_order.total,'amount',v_order.total,'status','Pagado','method',v_order.metodo_pago,'category','Pet Shop'),'Pet Shop',v_order.nombres||' '||v_order.apellidos,p_pedido_id)
    on conflict (petshop_pedido_id) where petshop_pedido_id is not null do nothing;
  end if;
end $$;
revoke all on function public.petshop_actualizar_estado(uuid,text,text) from public;
grant execute on function public.petshop_actualizar_estado(uuid,text,text) to authenticated;

-- Permite que el módulo de pedidos se actualice en vivo en otros equipos.
do $$ begin
  if not exists(select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename='petshop_orders') then
    alter publication supabase_realtime add table public.petshop_orders;
  end if;
end $$;



-- =====================================================================
-- Archivo incluido: supabase-demo-data.sql
-- =====================================================================
-- Datos de práctica marcados DEMO para que los módulos no aparezcan vacíos.
-- Propietarios, mascotas y transacciones usan IDs BIGINT autogenerados.
-- Los registros son ficticios; no representan clientes reales.
do $$
declare
  a bigint;
  b bigint;
  c bigint;
  pa bigint;
  pb bigint;
  pc bigint;
begin
  select id into a from public.propietarios where celular='900000001' limit 1;
  if a is null then
    insert into public.propietarios(nombre,celular,correo,consentimiento_comercial,consentimiento_fecha,consentimiento_canal,consentimiento_finalidad,documento_tipo,documento_numero,notas,preferencias)
    values ('DEMO · Ana Robles','900000001','ana.demo@example.test',true,now(),'WhatsApp','Ejemplo de marketing; no enviar','DNI','00000001','REGISTRO DE PRUEBA DEMO','{"communication":["WhatsApp"]}'::jsonb)
    returning id into a;
  end if;
  select id into b from public.propietarios where celular='900000002' limit 1;
  if b is null then
    insert into public.propietarios(nombre,celular,correo,consentimiento_comercial,documento_tipo,documento_numero,notas,preferencias)
    values ('DEMO · Luis Paredes','900000002','luis.demo@example.test',false,'DNI','00000002','REGISTRO DE PRUEBA DEMO','{}'::jsonb)
    returning id into b;
  end if;
  select id into c from public.propietarios where celular='900000003' limit 1;
  if c is null then
    insert into public.propietarios(nombre,celular,correo,consentimiento_comercial,consentimiento_fecha,consentimiento_canal,consentimiento_finalidad,documento_tipo,documento_numero,notas,preferencias)
    values ('DEMO · Carla Núñez','900000003','carla.demo@example.test',true,now(),'Correo electrónico','Ejemplo de marketing; no enviar','DNI','00000003','REGISTRO DE PRUEBA DEMO','{"communication":["Correo electrónico"]}'::jsonb)
    returning id into c;
  end if;

  select id into pa from public.mascotas where propietario_id=a and nombre='DEMO · Nube' limit 1;
  if pa is null then
    insert into public.mascotas(propietario_id,nombre,especie,raza,sexo,fecha_nacimiento,peso_kg,antecedentes,alergias,tratamientos,observaciones,esterilizada,calificacion,servicios)
    values (a,'DEMO · Nube','Perro','Mestizo','Hembra',(current_date-interval '3 years')::date,12.4,'Demo: control preventivo','Ninguna conocida','Ninguno','Ficha de práctica; sustituir con atención real','Sí',5,'[]'::jsonb)
    returning id into pa;
  end if;
  select id into pb from public.mascotas where propietario_id=b and nombre='DEMO · Bruno' limit 1;
  if pb is null then
    insert into public.mascotas(propietario_id,nombre,especie,raza,sexo,fecha_nacimiento,peso_kg,antecedentes,alergias,tratamientos,observaciones,esterilizada,calificacion,servicios)
    values (b,'DEMO · Bruno','Perro','Labrador','Macho',(current_date-interval '2 years')::date,24.1,'Demo: vacuna pendiente','Ninguna conocida','Ninguno','Ficha de práctica; sustituir con atención real','No',4,'[]'::jsonb)
    returning id into pb;
  end if;
  select id into pc from public.mascotas where propietario_id=c and nombre='DEMO · Misha' limit 1;
  if pc is null then
    insert into public.mascotas(propietario_id,nombre,especie,raza,sexo,fecha_nacimiento,peso_kg,antecedentes,alergias,tratamientos,observaciones,esterilizada,calificacion,servicios)
    values (c,'DEMO · Misha','Gato','Doméstico de pelo corto','Hembra',(current_date-interval '4 years')::date,4.6,'Demo: control anual','Ninguna conocida','Ninguno','Ficha de práctica; sustituir con atención real','Sí',5,'[]'::jsonb)
    returning id into pc;
  end if;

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

  insert into public.transacciones(fecha,propietario_id,mascota_id,producto_id,cantidad,monto,metodo_pago,estado,tipo,detalle,categoria,responsable)
  select current_date-4,a,pa,null,1,85,'Yape','Pagado','venta',jsonb_build_object('id','DEMO-VENTA-001','date',current_date-4,'clientId',a,'petId',pa,'description','DEMO · Control preventivo Nube','total',85,'paid',85,'balance',0,'status','Pagado','method','Yape','payments',jsonb_build_array(jsonb_build_object('date',current_date-4,'amount',85,'method','Yape')),'demo',true),'Atención DEMO','Equipo DEMO'
  where not exists(select 1 from public.transacciones where detalle->>'id'='DEMO-VENTA-001');
  insert into public.transacciones(fecha,propietario_id,mascota_id,producto_id,cantidad,monto,metodo_pago,estado,tipo,detalle,categoria,responsable)
  select current_date-2,b,pb,null,1,120,'Efectivo','Pendiente','venta',jsonb_build_object('id','DEMO-VENTA-002','date',current_date-2,'clientId',b,'petId',pb,'description','DEMO · Vacuna Bruno','total',120,'paid',0,'balance',120,'status','Pendiente','method','Efectivo','payments','[]'::jsonb,'demo',true),'Atención DEMO','Equipo DEMO'
  where not exists(select 1 from public.transacciones where detalle->>'id'='DEMO-VENTA-002');
  insert into public.transacciones(fecha,propietario_id,mascota_id,producto_id,cantidad,monto,metodo_pago,estado,tipo,detalle,categoria,responsable)
  select current_date-1,null,null,null,1,45,'Transferencia','Pagado','egreso',jsonb_build_object('id','DEMO-EGRESO-001','date',current_date-1,'description','DEMO · Insumos de práctica','category','Operación DEMO','amount',45,'status','Pagado','method','Transferencia','responsible','Equipo DEMO','demo',true),'Gasto DEMO','Equipo DEMO'
  where not exists(select 1 from public.transacciones where detalle->>'id'='DEMO-EGRESO-001');

  insert into public.crm_compromisos_financieros(id,tipo,concepto,tercero,monto,pagado,fecha_emision,fecha_vencimiento,estado,linea,notas)
  values
    ('da000000-0000-4000-8000-000000000001','Por cobrar','DEMO · Saldo de atención','DEMO · Luis Paredes',120,0,current_date-2,current_date+5,'Pendiente','Servicio veterinario','Registro ficticio de práctica.'),
    ('da000000-0000-4000-8000-000000000002','Por pagar','DEMO · Insumo veterinario','Proveedor DEMO',45,0,current_date-1,current_date+10,'Pendiente','Insumos','Registro ficticio de práctica.'),
    ('da000000-0000-4000-8000-000000000003','Sueldo','DEMO · Turno de práctica','Equipo DEMO',100,0,current_date,current_date+15,'Pendiente','Personal','Registro ficticio de práctica.')
  on conflict(id) do nothing;
end $$;
