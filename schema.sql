-- =========================================================
-- コミケ買い物リスト用（割り勘アプリと同じプロジェクトに追加）
-- Supabase の「SQLエディタ」に全部貼り付けて「Run」を押してください。
-- 何回実行しても壊れないように書いてあります。
-- 割り勘アプリの表には一切さわりません（名前がすべて comiket_ で始まります）。
-- =========================================================

-- イベント（1回のコミケ参加＝1イベント。URLの ?e= の値）
create table if not exists public.comiket_events (
  id uuid primary key,
  created_at timestamptz not null default now()
);

-- 変更の通し番号（差分を取りに行くための目印）
create sequence if not exists public.comiket_seq;

-- データ本体：メンバー・サークル・欲しいもの・地図・設定を1件ずつ保存
create table if not exists public.comiket_docs (
  event_id   uuid not null references public.comiket_events(id) on delete cascade,
  kind       text not null,          -- meta / member / circle / item / map
  id         text not null,
  data       jsonb,
  deleted    boolean not null default false,
  version    integer not null default 1,   -- 食い違いの判定に使う
  seq        bigint  not null default nextval('public.comiket_seq'),
  updated_at timestamptz not null default now(),
  updated_by text,
  primary key (event_id, kind, id)
);
create index if not exists comiket_docs_event_seq on public.comiket_docs (event_id, seq);

-- 表そのものは外から直接読めない・書けないようにする（下の関数経由だけ許可）
alter table public.comiket_events enable row level security;
alter table public.comiket_docs   enable row level security;
revoke all on public.comiket_events from anon, authenticated;
revoke all on public.comiket_docs   from anon, authenticated;

-- ---------------------------------------------------------
-- イベントを作る
-- ---------------------------------------------------------
create or replace function public.comiket_create_event(p_event uuid)
returns boolean
language sql
security definer
set search_path = public
as $$
  insert into public.comiket_events(id) values (p_event) on conflict do nothing;
  select true;
$$;

-- ---------------------------------------------------------
-- 差分を取る（p_after より新しい変更だけ）
-- ---------------------------------------------------------
create or replace function public.comiket_pull(p_event uuid, p_after bigint)
returns table(kind text, id text, data jsonb, deleted boolean, version integer,
              seq bigint, updated_at timestamptz, updated_by text)
language sql
stable
security definer
set search_path = public
as $$
  select d.kind, d.id, d.data, d.deleted, d.version, d.seq, d.updated_at, d.updated_by
  from public.comiket_docs d
  where d.event_id = p_event and d.seq > p_after
  order by d.seq
  limit 1000;
$$;

-- ---------------------------------------------------------
-- 変更を送る
--  p_ops: [{kind, id, data, deleted, base, by}, ...]
--  base = 端末が最後に見ていた version。サーバー側がそれより進んでいたら
--  上書きせず ok=false とサーバーの最新を返す（端末側で食い違いを処理する）
-- ---------------------------------------------------------
create or replace function public.comiket_push(p_event uuid, p_ops jsonb)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  op   jsonb;
  cur  public.comiket_docs%rowtype;
  res  jsonb := '[]'::jsonb;
  base integer;
begin
  if not exists (select 1 from public.comiket_events where id = p_event) then
    raise exception 'event not found';
  end if;
  if jsonb_typeof(p_ops) <> 'array' or jsonb_array_length(p_ops) > 200 then
    raise exception 'bad ops';
  end if;

  for op in select * from jsonb_array_elements(p_ops) loop
    if (op->>'kind') not in ('meta','member','circle','item','map')
       or length(coalesce(op->>'id','')) = 0
       or length(coalesce(op->>'data','')) > 50000 then
      raise exception 'bad op';
    end if;
    base := coalesce((op->>'base')::integer, 0);

    select * into cur from public.comiket_docs
      where event_id = p_event and kind = op->>'kind' and id = op->>'id'
      for update;

    if found and cur.version <> base then
      -- だれかが先に変えていた → 食い違い
      res := res || jsonb_build_array(jsonb_build_object(
        'ok', false, 'kind', cur.kind, 'id', cur.id, 'data', cur.data,
        'deleted', cur.deleted, 'version', cur.version, 'seq', cur.seq,
        'updated_by', cur.updated_by, 'updated_at', cur.updated_at));
    elsif found then
      update public.comiket_docs
        set data = op->'data',
            deleted = coalesce((op->>'deleted')::boolean, false),
            version = cur.version + 1,
            seq = nextval('public.comiket_seq'),
            updated_at = now(),
            updated_by = op->>'by'
        where event_id = p_event and kind = cur.kind and id = cur.id
        returning * into cur;
      res := res || jsonb_build_array(jsonb_build_object(
        'ok', true, 'kind', cur.kind, 'id', cur.id, 'version', cur.version, 'seq', cur.seq));
    else
      insert into public.comiket_docs(event_id, kind, id, data, deleted, updated_by)
        values (p_event, op->>'kind', op->>'id', op->'data',
                coalesce((op->>'deleted')::boolean, false), op->>'by')
        returning * into cur;
      res := res || jsonb_build_array(jsonb_build_object(
        'ok', true, 'kind', cur.kind, 'id', cur.id, 'version', cur.version, 'seq', cur.seq));
    end if;
  end loop;
  return res;
end;
$$;

revoke all on function public.comiket_create_event(uuid)  from public;
revoke all on function public.comiket_pull(uuid, bigint)  from public;
revoke all on function public.comiket_push(uuid, jsonb)   from public;
grant execute on function public.comiket_create_event(uuid) to anon, authenticated;
grant execute on function public.comiket_pull(uuid, bigint) to anon, authenticated;
grant execute on function public.comiket_push(uuid, jsonb)  to anon, authenticated;

-- ---------------------------------------------------------
-- 画像（お品書き・欲しいもの・地図）の置き場所
--  読むのはURLを知っている人だけ（イベントIDがURLに入るので推測できない）
--  上書き・削除はできない（同じ名前では保存しない作り）
-- ---------------------------------------------------------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('comiket', 'comiket', true, 5242880, array['image/jpeg','image/png','image/webp'])
on conflict (id) do nothing;

drop policy if exists "comiket images upload" on storage.objects;
create policy "comiket images upload" on storage.objects
  for insert to anon, authenticated
  with check (bucket_id = 'comiket');
