-- ============================================================================
-- FajrClub — Supabase Postgres Schema, RLS Policies & RPC Functions (v1)
-- ============================================================================
-- Architecture:
--   * Zero GPS coordinates or prayer locations ever stored on server.
--   * Frictionless 6-character uppercase MSA & friend club join codes.
--   * Anonymous Auth (plus optional Sign in with Apple) — auth.uid() required.
--   * Row-Level Security (RLS) enforced on every table; no open chat feeds.
--   * Typed MSA/Creator affiliate_codes table for 20% net Ramadan Iftar share.
-- ============================================================================

create extension if not exists pgcrypto;

-- ----------------------------------------------------------------------------
-- 1. Tables
-- ----------------------------------------------------------------------------

create table if not exists public.clubs (
    id uuid primary key default gen_random_uuid(),
    code text not null unique check (code ~ '^[A-Z0-9]{6}$'),
    name text not null check (char_length(trim(name)) between 2 and 60),
    campus_or_masjid text not null default '' check (char_length(campus_or_masjid) <= 80),
    creator_user_id uuid not null references auth.users(id) on delete cascade,
    created_at timestamptz not null default now()
);

create table if not exists public.club_members (
    club_id uuid not null references public.clubs(id) on delete cascade,
    user_id uuid not null references auth.users(id) on delete cascade,
    display_name text not null check (char_length(trim(display_name)) between 1 and 32),
    current_streak integer not null default 0 check (current_streak >= 0),
    longest_streak integer not null default 0 check (longest_streak >= 0),
    last_fajr_date date,
    joined_at timestamptz not null default now(),
    primary key (club_id, user_id)
);

create table if not exists public.fajr_checkins (
    id uuid primary key default gen_random_uuid(),
    user_id uuid not null references auth.users(id) on delete cascade,
    club_id uuid not null references public.clubs(id) on delete cascade,
    local_date date not null,
    checked_in_at timestamptz not null default now(),
    unique (user_id, club_id, local_date)
);

create table if not exists public.affiliate_codes (
    code text primary key check (code ~ '^[A-Z0-9]{3,16}$'),
    partner_name text not null check (char_length(trim(partner_name)) between 2 and 80),
    partner_type text not null check (partner_type in ('msa', 'creator', 'masjid')),
    discount_percent integer not null default 15 check (discount_percent between 0 and 50),
    iftar_share_percent integer not null default 20 check (iftar_share_percent between 0 and 50),
    is_active boolean not null default true,
    created_at timestamptz not null default now()
);

create index if not exists idx_club_members_user_id on public.club_members(user_id);
create index if not exists idx_fajr_checkins_club_date on public.fajr_checkins(club_id, local_date);

-- ----------------------------------------------------------------------------
-- 2. Row-Level Security (RLS)
-- ----------------------------------------------------------------------------

alter table public.clubs enable row level security;
alter table public.club_members enable row level security;
alter table public.fajr_checkins enable row level security;
alter table public.affiliate_codes enable row level security;

-- Helper predicate: is caller a member of the given club?
create or replace function public.is_club_member(target_club_id uuid)
returns boolean
language sql
security definer
stable
set search_path = public
as $$
    select exists (
        select 1
        from public.club_members cm
        where cm.club_id = target_club_id
          and cm.user_id = auth.uid()
    );
$$;

-- clubs: members can read their clubs; authenticated users can create clubs
drop policy if exists "clubs_select_member" on public.clubs;
create policy "clubs_select_member"
on public.clubs for select
to authenticated
using (public.is_club_member(id) or creator_user_id = auth.uid());

drop policy if exists "clubs_insert_authenticated" on public.clubs;
create policy "clubs_insert_authenticated"
on public.clubs for insert
to authenticated
with check (creator_user_id = auth.uid());

drop policy if exists "clubs_delete_creator" on public.clubs;
create policy "clubs_delete_creator"
on public.clubs for delete
to authenticated
using (creator_user_id = auth.uid());

-- club_members: members can read roster of clubs they belong to; users manage own membership
drop policy if exists "club_members_select_same_club" on public.club_members;
create policy "club_members_select_same_club"
on public.club_members for select
to authenticated
using (public.is_club_member(club_id));

drop policy if exists "club_members_insert_self" on public.club_members;
create policy "club_members_insert_self"
on public.club_members for insert
to authenticated
with check (user_id = auth.uid());

drop policy if exists "club_members_update_self" on public.club_members;
create policy "club_members_update_self"
on public.club_members for update
to authenticated
using (user_id = auth.uid())
with check (user_id = auth.uid());

drop policy if exists "club_members_delete_self" on public.club_members;
create policy "club_members_delete_self"
on public.club_members for delete
to authenticated
using (user_id = auth.uid());

-- fajr_checkins: members can read check-ins in their club; users insert/delete own check-ins
drop policy if exists "fajr_checkins_select_same_club" on public.fajr_checkins;
create policy "fajr_checkins_select_same_club"
on public.fajr_checkins for select
to authenticated
using (public.is_club_member(club_id));

drop policy if exists "fajr_checkins_insert_self" on public.fajr_checkins;
create policy "fajr_checkins_insert_self"
on public.fajr_checkins for insert
to authenticated
with check (user_id = auth.uid() and public.is_club_member(club_id));

drop policy if exists "fajr_checkins_delete_self" on public.fajr_checkins;
create policy "fajr_checkins_delete_self"
on public.fajr_checkins for delete
to authenticated
using (user_id = auth.uid());

-- affiliate_codes: read-only public lookup of active codes (no writes from client)
drop policy if exists "affiliate_codes_select_active" on public.affiliate_codes;
create policy "affiliate_codes_select_active"
on public.affiliate_codes for select
to anon, authenticated
using (is_active = true);

-- ----------------------------------------------------------------------------
-- 3. RPC Functions (Atomic 6-char Join, Create, Fajr Check-In, Data Deletion)
-- ----------------------------------------------------------------------------

create or replace function public.generate_club_code()
returns text
language plpgsql
as $$
declare
    alphabet constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    candidate text;
    i integer;
begin
    loop
        candidate := '';
        for i in 1..6 loop
            candidate := candidate || substr(alphabet, 1 + floor(random() * length(alphabet))::integer, 1);
        end loop;
        exit when not exists (select 1 from public.clubs where code = candidate);
    end loop;
    return candidate;
end;
$$;

create or replace function public.create_club(
    p_name text,
    p_campus_or_masjid text,
    p_display_name text,
    p_custom_code text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
    v_uid uuid := auth.uid();
    v_code text;
    v_club public.clubs;
begin
    if v_uid is null then
        raise exception 'Authentication required';
    end if;

    if p_custom_code is not null and char_length(trim(p_custom_code)) > 0 then
        v_code := upper(trim(p_custom_code));
        if v_code !~ '^[A-Z0-9]{6}$' then
            raise exception 'Club code must be 6 uppercase letters or digits';
        end if;
    else
        v_code := public.generate_club_code();
    end if;

    insert into public.clubs (code, name, campus_or_masjid, creator_user_id)
    values (v_code, trim(p_name), coalesce(trim(p_campus_or_masjid), ''), v_uid)
    returning * into v_club;

    insert into public.club_members (club_id, user_id, display_name)
    values (v_club.id, v_uid, trim(p_display_name))
    on conflict (club_id, user_id) do update
        set display_name = excluded.display_name;

    return jsonb_build_object(
        'id', v_club.id,
        'code', v_club.code,
        'name', v_club.name,
        'campus_or_masjid', v_club.campus_or_masjid,
        'created_at', v_club.created_at
    );
end;
$$;

create or replace function public.join_club_by_code(
    p_code text,
    p_display_name text
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
    v_uid uuid := auth.uid();
    v_club public.clubs;
begin
    if v_uid is null then
        raise exception 'Authentication required';
    end if;

    select * into v_club
    from public.clubs
    where code = upper(trim(p_code));

    if v_club.id is null then
        raise exception 'No FajrClub found with code %', upper(trim(p_code));
    end if;

    insert into public.club_members (club_id, user_id, display_name)
    values (v_club.id, v_uid, trim(p_display_name))
    on conflict (club_id, user_id) do update
        set display_name = excluded.display_name;

    return jsonb_build_object(
        'id', v_club.id,
        'code', v_club.code,
        'name', v_club.name,
        'campus_or_masjid', v_club.campus_or_masjid,
        'created_at', v_club.created_at
    );
end;
$$;

create or replace function public.record_fajr_checkin(
    p_club_id uuid,
    p_local_date date
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
    v_uid uuid := auth.uid();
    v_member public.club_members;
    v_new_streak integer;
begin
    if v_uid is null then
        raise exception 'Authentication required';
    end if;

    select * into v_member
    from public.club_members
    where club_id = p_club_id and user_id = v_uid
    for update;

    if v_member.user_id is null then
        raise exception 'Join this club before checking in';
    end if;

    insert into public.fajr_checkins (user_id, club_id, local_date)
    values (v_uid, p_club_id, p_local_date)
    on conflict (user_id, club_id, local_date) do nothing;

    if v_member.last_fajr_date = p_local_date then
        v_new_streak := v_member.current_streak;
    elsif v_member.last_fajr_date = (p_local_date - 1) then
        v_new_streak := v_member.current_streak + 1;
    else
        v_new_streak := 1;
    end if;

    update public.club_members
    set current_streak = v_new_streak,
        longest_streak = greatest(longest_streak, v_new_streak),
        last_fajr_date = greatest(coalesce(last_fajr_date, p_local_date), p_local_date)
    where club_id = p_club_id and user_id = v_uid
    returning * into v_member;

    return jsonb_build_object(
        'club_id', v_member.club_id,
        'current_streak', v_member.current_streak,
        'longest_streak', v_member.longest_streak,
        'last_fajr_date', v_member.last_fajr_date
    );
end;
$$;

-- Guideline 5.1.1(v): One-tap self-service deletion of all club records for caller
create or replace function public.delete_my_club_data()
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
    v_uid uuid := auth.uid();
begin
    if v_uid is null then
        raise exception 'Authentication required';
    end if;

    delete from public.fajr_checkins where user_id = v_uid;
    delete from public.club_members where user_id = v_uid;
    delete from public.clubs
    where creator_user_id = v_uid
      and not exists (select 1 from public.club_members cm where cm.club_id = clubs.id);
end;
$$;

-- ----------------------------------------------------------------------------
-- 4. Seed Starter Partner & Pilot Affiliate Codes
-- ----------------------------------------------------------------------------

insert into public.affiliate_codes (code, partner_name, partner_type, discount_percent, iftar_share_percent, is_active)
values
    ('UNCMSA', 'UNC Chapel Hill MSA', 'msa', 15, 20, true),
    ('NCSU27', 'NC State MSA', 'msa', 15, 20, true),
    ('DUKE27', 'Duke University MSA', 'msa', 15, 20, true),
    ('UNCC27', 'UNC Charlotte MSA', 'msa', 15, 20, true),
    ('MCC27',  'Muslim Community Center Charlotte', 'masjid', 15, 20, true),
    ('DEMO27', 'FajrClub Pilot Partner', 'msa', 15, 20, true)
on conflict (code) do nothing;
