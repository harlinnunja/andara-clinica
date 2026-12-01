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
    insert into public.transacciones(id,fecha,propietario_id,mascota_id,producto_id,cantidad,monto,metodo_pago,estado,tipo,detalle,categoria,responsable,petshop_pedido_id)
    values(gen_random_uuid(),current_date,null,null,null,1,v_order.total,v_order.metodo_pago,'Pagado','venta',jsonb_build_object('id',p_pedido_id,'codigo',v_order.codigo,'date',current_date,'description','Pedido Pet Shop '||v_order.codigo,'total',v_order.total,'amount',v_order.total,'status','Pagado','method',v_order.metodo_pago,'category','Pet Shop'),'Pet Shop',v_order.nombres||' '||v_order.apellidos,p_pedido_id)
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
