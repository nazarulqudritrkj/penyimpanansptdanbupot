-- ============================================================================
-- TAXVAULT INDONESIA - FINAL SUPABASE SCHEMA (ALL-IN-ONE, TANPA LOGIN/REGIS)
-- ============================================================================
-- Jalankan SATU script ini di Supabase Dashboard -> SQL Editor.
-- Script ini idempotent (aman dijalankan ulang tanpa error).
-- Mencakup:
--   1. Extension & ENUM types
--   2. Tabel: user_profiles, companies, tax_documents, audit_logs
--   3. Indexes untuk pencarian & hierarki folder
--   4. Triggers: updated_at, handle_new_user, handle_document_revision
--   5. RPC helper: get_monthly_completeness
--   6. Row Level Security (RLS) & policies akses langsung (anon & authenticated)
--   7. Storage bucket `tax-vault` & policies akses langsung
--
-- PERINGATAN KEAMANAN:
--   Karena login/registrasi dinonaktifkan, policy `anon` mengizinkan siapa pun
--   yang memiliki URL aplikasi dan publishable key untuk membaca/mengubah data.
-- ============================================================================

-- 1. Extensions & ENUMs
create extension if not exists pgcrypto;

do $$
begin
  if not exists (select 1 from pg_type where typname = 'app_role') then
    create type public.app_role as enum ('admin', 'staff_pajak', 'viewer');
  end if;

  if not exists (select 1 from pg_type where typname = 'tax_category') then
    create type public.tax_category as enum (
      'spt_masa',
      'spt_tahunan',
      'bupot_pph21',
      'bupot_pph23',
      'bupot_pph4_2',
      'bupot_pph15',
      'bupot_pph26',
      'lampiran'
    );
  end if;

  if not exists (select 1 from pg_type where typname = 'audit_action') then
    create type public.audit_action as enum (
      'upload',
      'download',
      'download_zip',
      'delete',
      'update_meta',
      'company_create',
      'company_update'
    );
  end if;
end $$;

-- 2. Tables
-- 2a. User profiles (tetap dipertahankan untuk kompatibilitas skema)
create table if not exists public.user_profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  email text not null,
  full_name text not null default '',
  role public.app_role not null default 'viewer',
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- 2b. Master PT / Wajib Pajak
create table if not exists public.companies (
  id uuid primary key default gen_random_uuid(),
  npwp text not null unique,
  name text not null,
  pic_name text not null default '',
  notes text not null default '',
  is_active boolean not null default true,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint chk_npwp_not_empty check (char_length(trim(npwp)) >= 15)
);

-- 2c. Metadata Dokumen Pajak & Versi Revisi
-- Hierarki path di Storage bucket `tax-vault`:
--   {npwp_digits}/{tax_year}/{period_month_2digit}/{category}/{standardized_file_name}
create table if not exists public.tax_documents (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies(id) on delete restrict,
  tax_year smallint not null check (tax_year between 2000 and 2100),
  period_month smallint not null check (period_month between 1 and 12),
  category public.tax_category not null,
  tax_type text not null default '',
  document_number text not null default '',
  issue_date date,
  dpp_amount numeric(18, 2),
  pph_amount numeric(18, 2),
  revision_number smallint not null default 0 check (revision_number >= 0),
  parent_document_id uuid references public.tax_documents(id) on delete set null,
  is_latest boolean not null default true,
  original_file_name text not null,
  stored_file_name text not null,
  storage_path text not null unique,
  mime_type text not null default 'application/octet-stream',
  file_extension text not null default '',
  file_size_bytes bigint not null check (file_size_bytes >= 0),
  notes text not null default '',
  uploaded_by uuid references auth.users(id) on delete set null,
  uploaded_by_email text not null default '',
  is_deleted boolean not null default false,
  deleted_at timestamptz,
  deleted_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- 2d. Audit Logs
create table if not exists public.audit_logs (
  id uuid primary key default gen_random_uuid(),
  user_id uuid references auth.users(id) on delete set null,
  user_email text not null default '',
  action public.audit_action not null,
  company_id uuid references public.companies(id) on delete set null,
  document_id uuid references public.tax_documents(id) on delete set null,
  target_path text not null default '',
  file_count integer not null default 1,
  details jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

-- 3. Indexes
create index if not exists idx_companies_active_name
  on public.companies (is_active, name);

create index if not exists idx_tax_docs_hierarchy
  on public.tax_documents (company_id, tax_year, period_month, category)
  where is_deleted = false;

create index if not exists idx_tax_docs_latest
  on public.tax_documents (is_latest, is_deleted, tax_year, period_month);

create index if not exists idx_tax_docs_created_at
  on public.tax_documents (created_at desc);

create index if not exists idx_tax_docs_doc_number
  on public.tax_documents (document_number);

create index if not exists idx_tax_docs_search
  on public.tax_documents
  using gin (to_tsvector('simple', coalesce(stored_file_name, '') || ' ' || coalesce(original_file_name, '') || ' ' || coalesce(document_number, '') || ' ' || coalesce(tax_type, '')));

create index if not exists idx_audit_logs_created_at
  on public.audit_logs (created_at desc);

create index if not exists idx_audit_logs_company_action
  on public.audit_logs (company_id, action, created_at desc);

-- 4. Functions & Triggers
create or replace function public.handle_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

drop trigger if exists trg_user_profiles_updated_at on public.user_profiles;
create trigger trg_user_profiles_updated_at
  before update on public.user_profiles
  for each row execute function public.handle_updated_at();

drop trigger if exists trg_companies_updated_at on public.companies;
create trigger trg_companies_updated_at
  before update on public.companies
  for each row execute function public.handle_updated_at();

drop trigger if exists trg_tax_documents_updated_at on public.tax_documents;
create trigger trg_tax_documents_updated_at
  before update on public.tax_documents
  for each row execute function public.handle_updated_at();

-- Trigger otomatis menandai versi lama sebagai is_latest = false saat pembetulan diunggah
create or replace function public.handle_document_revision()
returns trigger
language plpgsql
as $$
begin
  if new.parent_document_id is not null then
    update public.tax_documents
    set is_latest = false
    where (id = new.parent_document_id or parent_document_id = new.parent_document_id)
      and id <> new.id
      and is_deleted = false;
  end if;
  return new;
end;
$$;

drop trigger if exists trg_tax_documents_revision on public.tax_documents;
create trigger trg_tax_documents_revision
  after insert on public.tax_documents
  for each row execute function public.handle_document_revision();

-- RPC: Matriks kelengkapan bulanan per PT untuk 1 tahun pajak
create or replace function public.get_monthly_completeness(p_year smallint)
returns table (
  company_id uuid,
  company_name text,
  npwp text,
  period_month smallint,
  total_files bigint,
  has_spt boolean,
  has_bupot boolean,
  status text
)
language sql
stable
security invoker
as $$
  with months as (
    select generate_series(1, 12)::smallint as m
  ),
  agg as (
    select
      d.company_id,
      d.period_month,
      count(*) filter (where d.is_deleted = false) as total_files,
      bool_or(d.category in ('spt_masa', 'spt_tahunan')) as has_spt,
      bool_or(d.category in ('bupot_pph21', 'bupot_pph23', 'bupot_pph4_2', 'bupot_pph15', 'bupot_pph26')) as has_bupot
    from public.tax_documents d
    where d.tax_year = p_year
      and d.is_deleted = false
    group by d.company_id, d.period_month
  )
  select
    c.id as company_id,
    c.name as company_name,
    c.npwp,
    m.m as period_month,
    coalesce(a.total_files, 0) as total_files,
    coalesce(a.has_spt, false) as has_spt,
    coalesce(a.has_bupot, false) as has_bupot,
    case
      when coalesce(a.total_files, 0) = 0 then 'kosong'
      when coalesce(a.has_spt, false) and coalesce(a.has_bupot, false) then 'lengkap'
      else 'kurang'
    end as status
  from public.companies c
  cross join months m
  left join agg a
    on a.company_id = c.id and a.period_month = m.m
  where c.is_active = true
  order by c.name asc, m.m asc;
$$;

-- 5. Row Level Security (RLS) - Akses Langsung Tanpa Login
alter table public.user_profiles enable row level security;
alter table public.companies enable row level security;
alter table public.tax_documents enable row level security;
alter table public.audit_logs enable row level security;

-- Bersihkan policy lama (auth) bila ada
drop policy if exists "companies_select_authenticated" on public.companies;
drop policy if exists "companies_insert_writer" on public.companies;
drop policy if exists "companies_update_writer" on public.companies;
drop policy if exists "companies_delete_admin" on public.companies;

drop policy if exists "tax_docs_select_authenticated" on public.tax_documents;
drop policy if exists "tax_docs_insert_writer" on public.tax_documents;
drop policy if exists "tax_docs_update_writer" on public.tax_documents;
drop policy if exists "tax_docs_delete_admin" on public.tax_documents;

drop policy if exists "audit_logs_select_authenticated" on public.audit_logs;
drop policy if exists "audit_logs_insert_authenticated" on public.audit_logs;

-- Policy akses langsung untuk anon & authenticated
drop policy if exists "companies_anon_all" on public.companies;
create policy "companies_anon_all"
  on public.companies for all
  to anon, authenticated
  using (true)
  with check (true);

drop policy if exists "tax_docs_anon_all" on public.tax_documents;
create policy "tax_docs_anon_all"
  on public.tax_documents for all
  to anon, authenticated
  using (true)
  with check (true);

drop policy if exists "audit_logs_anon_all" on public.audit_logs;
create policy "audit_logs_anon_all"
  on public.audit_logs for all
  to anon, authenticated
  using (true)
  with check (true);

-- 6. Storage Bucket `tax-vault` & Policies Akses Langsung
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'tax-vault',
  'tax-vault',
  false,
  52428800, -- 50 MB per file
  array[
    'application/pdf',
    'application/zip',
    'application/x-zip-compressed',
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    'application/vnd.ms-excel',
    'text/csv',
    'image/jpeg',
    'image/png',
    'image/webp'
  ]
)
on conflict (id) do update set
  public = false,
  file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "tax_vault_read_authenticated" on storage.objects;
drop policy if exists "tax_vault_insert_writer" on storage.objects;
drop policy if exists "tax_vault_update_writer" on storage.objects;
drop policy if exists "tax_vault_delete_admin" on storage.objects;

drop policy if exists "tax_vault_anon_all" on storage.objects;
create policy "tax_vault_anon_all"
  on storage.objects for all
  to anon, authenticated
  using (bucket_id = 'tax-vault')
  with check (bucket_id = 'tax-vault');
