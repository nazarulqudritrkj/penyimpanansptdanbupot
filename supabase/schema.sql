-- ============================================================================
-- PENYIMPANAN FILE PT & FOLDER - FINAL SUPABASE SCHEMA (SIMPLE & TANPA LOGIN)
-- ============================================================================
-- Jalankan SATU script ini di Supabase Dashboard -> SQL Editor.
-- Script ini idempotent (aman dijalankan ulang tanpa error).
-- ============================================================================

create extension if not exists pgcrypto;

-- 1. Tabel Nama PT
create table if not exists public.vault_companies (
  id uuid primary key default gen_random_uuid(),
  name text not null unique,
  created_at timestamptz not null default now(),
  constraint chk_vault_company_name check (char_length(trim(name)) > 0)
);

-- 2. Tabel Nama Folder (di dalam PT)
create table if not exists public.vault_folders (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.vault_companies(id) on delete cascade,
  name text not null,
  created_at timestamptz not null default now(),
  constraint chk_vault_folder_name check (char_length(trim(name)) > 0),
  unique (company_id, name)
);

-- 3. Tabel File (hanya data file, tanpa form metadata)
create table if not exists public.vault_files (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.vault_companies(id) on delete cascade,
  folder_id uuid not null references public.vault_folders(id) on delete cascade,
  file_name text not null,
  storage_path text not null unique,
  file_size_bytes bigint not null default 0,
  mime_type text not null default 'application/octet-stream',
  created_at timestamptz not null default now()
);

create index if not exists idx_vault_folders_company
  on public.vault_folders (company_id, name);

create index if not exists idx_vault_files_folder
  on public.vault_files (folder_id, created_at desc);

-- 4. RLS Akses Langsung Tanpa Login (anon & authenticated)
alter table public.vault_companies enable row level security;
alter table public.vault_folders enable row level security;
alter table public.vault_files enable row level security;

drop policy if exists "vault_companies_all" on public.vault_companies;
create policy "vault_companies_all"
  on public.vault_companies for all
  to anon, authenticated
  using (true)
  with check (true);

drop policy if exists "vault_folders_all" on public.vault_folders;
create policy "vault_folders_all"
  on public.vault_folders for all
  to anon, authenticated
  using (true)
  with check (true);

drop policy if exists "vault_files_all" on public.vault_files;
create policy "vault_files_all"
  on public.vault_files for all
  to anon, authenticated
  using (true)
  with check (true);

-- 5. Storage Bucket `tax-vault` & Policy Akses Langsung
insert into storage.buckets (id, name, public, file_size_limit)
values ('tax-vault', 'tax-vault', false, 52428800) -- 50 MB per file
on conflict (id) do update set
  file_size_limit = excluded.file_size_limit;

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
