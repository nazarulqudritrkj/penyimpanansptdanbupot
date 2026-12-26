-- ============================================================================
-- TAXVAULT INDONESIA - POLICIES AKSES LANGSUNG (TANPA LOGIN / REGISTRASI)
-- ============================================================================
-- Jalankan script ini di Supabase Dashboard -> SQL Editor (satu kali)
-- agar Flutter Web di GitHub Pages bisa membaca, mengunggah, mengunduh,
-- dan menghapus dokumen tanpa fitur login.
--
-- PERINGATAN: Dengan policy ini, siapa pun yang memiliki URL aplikasi
-- (dan publishable key) dapat mengakses serta mengubah data di tabel ini.
-- ============================================================================

-- 1. companies
drop policy if exists "companies_select_authenticated" on public.companies;
drop policy if exists "companies_insert_writer" on public.companies;
drop policy if exists "companies_update_writer" on public.companies;
drop policy if exists "companies_delete_admin" on public.companies;

drop policy if exists "companies_anon_all" on public.companies;
create policy "companies_anon_all"
  on public.companies for all
  to anon, authenticated
  using (true)
  with check (true);

-- 2. tax_documents
drop policy if exists "tax_docs_select_authenticated" on public.tax_documents;
drop policy if exists "tax_docs_insert_writer" on public.tax_documents;
drop policy if exists "tax_docs_update_writer" on public.tax_documents;
drop policy if exists "tax_docs_delete_admin" on public.tax_documents;

drop policy if exists "tax_docs_anon_all" on public.tax_documents;
create policy "tax_docs_anon_all"
  on public.tax_documents for all
  to anon, authenticated
  using (true)
  with check (true);

-- 3. audit_logs
drop policy if exists "audit_logs_select_authenticated" on public.audit_logs;
drop policy if exists "audit_logs_insert_authenticated" on public.audit_logs;

drop policy if exists "audit_logs_anon_all" on public.audit_logs;
create policy "audit_logs_anon_all"
  on public.audit_logs for all
  to anon, authenticated
  using (true)
  with check (true);

-- 4. Storage bucket `tax-vault`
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
