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
