-- 캘린더 연동 저장소. Supabase의 SQL Editor에 통째로 붙여 넣고 Run을 누른다.
-- 내용(v)은 기기에서 암호화되어 오므로 여기서는 읽을 수 없다. 표는 직접 못 보고 아래 함수로만 쓴다.

create table if not exists public.cal_rooms (
  room  text primary key,
  rev   bigint not null default 0,
  bytes bigint not null default 0,
  seen  timestamptz not null default now()
);
create table if not exists public.cal_items (
  room  text not null references public.cal_rooms on delete cascade,
  id    text not null,
  photo boolean not null default false,
  v     text,
  rev   bigint not null,
  primary key (room, id)
);
create index if not exists cal_items_rev on public.cal_items (room, rev) where not photo;

alter table public.cal_rooms enable row level security;
alter table public.cal_items enable row level security;
revoke all on public.cal_rooms, public.cal_items from anon, authenticated;

-- 올리기: 방마다 한 번에 하나씩 처리해서 번호(rev)가 빠지지 않는다
create or replace function public.cal_push(p_room text, p_items jsonb) returns bigint
language plpgsql security definer set search_path = '' as $$
declare r bigint; b bigint; it jsonb; k text; x text; o bigint;
begin
  if p_room !~ '^[0-9a-f]{64}$' or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) not between 1 and 100 then
    raise exception 'bad_request';
  end if;
  insert into public.cal_rooms (room) values (p_room) on conflict do nothing;
  update public.cal_rooms set rev = rev + 1, seen = now() where room = p_room returning rev, bytes into r, b;
  for it in select value from jsonb_array_elements(p_items) loop
    k := it->>'id'; x := it->>'v';
    if k is null or k !~ '^[0-9a-f]{64}$' or length(x) > 400000 then raise exception 'bad_request'; end if;
    select coalesce(length(v), 0) + 200 into o from public.cal_items where room = p_room and id = k;
    b := b + coalesce(length(x), 0) + 200 - coalesce(o, 0);
    insert into public.cal_items (room, id, photo, v, rev) values (p_room, k, coalesce((it->>'photo')::boolean, false), x, r)
      on conflict (room, id) do update set v = excluded.v, rev = excluded.rev;
  end loop;
  if b > 80000000 then raise exception 'quota_exceeded'; end if;
  update public.cal_rooms set bytes = b where room = p_room;
  return r;
end $$;

-- 받기: 지난번 번호 뒤에 바뀐 것만. 사진은 필요할 때 하나씩 받는다
create or replace function public.cal_pull(p_room text, p_since bigint) returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'rev', coalesce((select rev from public.cal_rooms where room = p_room), 0),
    'items', coalesce((select jsonb_agg(jsonb_build_object('id', id, 'v', v, 'rev', rev)) from public.cal_items
                       where room = p_room and not photo and rev > p_since), '[]'::jsonb));
$$;

create or replace function public.cal_photo(p_room text, p_id text) returns text
language sql stable security definer set search_path = '' as $$
  select v from public.cal_items where room = p_room and id = p_id and photo;
$$;

revoke all on function public.cal_push(text, jsonb), public.cal_pull(text, bigint), public.cal_photo(text, text) from public;
grant execute on function public.cal_push(text, jsonb), public.cal_pull(text, bigint), public.cal_photo(text, text) to anon, authenticated;
