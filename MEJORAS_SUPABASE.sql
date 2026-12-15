-- MI INVENTARIO: mejoras para ventas, stock e imágenes
-- Ejecuta este script en Supabase > SQL Editor.
-- 1) Agrega URL de imagen a productos.
alter table public.productos add column if not exists imagen_url text;

-- 2) Registra venta y descuenta stock en una sola transacción.
-- Si no hay existencias suficientes, la operación falla sin registrar la venta.
create or replace function public.registrar_venta_y_descontar_stock(
  p_producto_id uuid,
  p_cantidad integer,
  p_plataforma text,
  p_precio_unitario numeric,
  p_costo_unitario numeric,
  p_comision_ml numeric default 0,
  p_envio_descontado numeric default 0,
  p_otros_cargos numeric default 0,
  p_fecha_venta date default current_date
)
returns json
language plpgsql
security invoker
set search_path = public
as $$
declare
  v_producto public.productos%rowtype;
  v_venta_id uuid;
begin
  if auth.uid() is null then
    raise exception 'Debes iniciar sesión para registrar ventas.';
  end if;
  if p_cantidad is null or p_cantidad < 1 then
    raise exception 'La cantidad debe ser mayor que cero.';
  end if;

  select * into v_producto
  from public.productos
  where id = p_producto_id
  for update;

  if not found then
    raise exception 'El producto no existe.';
  end if;
  if coalesce(v_producto.stock,0) < p_cantidad then
    raise exception 'Stock insuficiente. Disponible: %', coalesce(v_producto.stock,0);
  end if;

  update public.productos
  set stock = stock - p_cantidad
  where id = p_producto_id;

  insert into public.ventas (
    producto_id, producto_nombre, cantidad, plataforma,
    precio_unitario, costo_unitario, comision_ml,
    envio_descontado, otros_cargos, fecha_venta, usuario_id
  ) values (
    p_producto_id, v_producto.nombre, p_cantidad, p_plataforma,
    p_precio_unitario, p_costo_unitario, coalesce(p_comision_ml,0),
    coalesce(p_envio_descontado,0), coalesce(p_otros_cargos,0),
    coalesce(p_fecha_venta,current_date), auth.uid()
  ) returning id into v_venta_id;

  return json_build_object('venta_id',v_venta_id,'stock_restante',v_producto.stock-p_cantidad);
end;
$$;

grant execute on function public.registrar_venta_y_descontar_stock(uuid,integer,text,numeric,numeric,numeric,numeric,numeric,date) to authenticated;

-- 3) Imágenes: crea en Storage un bucket público llamado imagenes-productos.
-- Después agrega políticas para que usuarios autenticados puedan subir/actualizar/borrar:
-- INSERT policy: bucket_id = 'imagenes-productos' AND auth.role() = 'authenticated'
-- UPDATE/DELETE policies: misma condición. Lectura pública desde el bucket público.


-- 4) Registro de envíos motorizados de Quito.
-- Es una tabla adicional: no modifica productos, ventas ni las tarifas existentes.
create table if not exists public.envios (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  destinatario text not null,
  telefono text not null,
  direccion text not null,
  precio numeric(10,2) not null check (precio >= 0),
  estado text not null default 'pendiente'
    check (estado in ('pendiente','en_camino','entregado','cancelado')),
  observaciones text,
  latitud double precision,
  longitud double precision,
  created_at timestamptz not null default now()
);

create index if not exists envios_user_created_idx
  on public.envios (user_id, created_at desc);

alter table public.envios enable row level security;

drop policy if exists "Usuarios leen sus envios" on public.envios;
create policy "Usuarios leen sus envios"
  on public.envios for select to authenticated
  using (user_id = auth.uid());

drop policy if exists "Usuarios crean sus envios" on public.envios;
create policy "Usuarios crean sus envios"
  on public.envios for insert to authenticated
  with check (user_id = auth.uid());

drop policy if exists "Usuarios actualizan sus envios" on public.envios;
create policy "Usuarios actualizan sus envios"
  on public.envios for update to authenticated
  using (user_id = auth.uid())
  with check (user_id = auth.uid());

drop policy if exists "Usuarios eliminan sus envios" on public.envios;
create policy "Usuarios eliminan sus envios"
  on public.envios for delete to authenticated
  using (user_id = auth.uid());

grant select, insert, update, delete on public.envios to authenticated;
