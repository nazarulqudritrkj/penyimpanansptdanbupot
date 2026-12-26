// Supabase Edge Function: create-tax-zip
// Path: supabase/functions/create-tax-zip/index.ts
//
// Fungsi ini mengunduh file SPT & Bupot dari bucket privat `tax-vault`
// berdasarkan filter (company_id, tax_year, period_month, category_group, document_ids),
// mengompresnya menjadi file .ZIP dengan struktur folder:
//   {PT}_{NPWP}/{YYYY}/{MM}/{Kategori}/{NamaFileStandar}
// mengunggah hasil ZIP sementara ke `_temp_exports/` di bucket `tax-vault`,
// mencatat aktivitas ke tabel `audit_logs`, lalu mengembalikan signed download URL.
//
// Deploy:
//   supabase functions deploy create-tax-zip
//
// Secrets (otomatis tersedia di Supabase Edge Runtime):
//   SUPABASE_URL
//   SUPABASE_ANON_KEY
//   SUPABASE_SERVICE_ROLE_KEY

import { serve } from "https://deno.land/std@0.224.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.1";
import JSZip from "https://esm.sh/jszip@3.10.1";

const CORS_HEADERS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const BUCKET_NAME = Deno.env.get("TAX_VAULT_BUCKET") ?? "tax-vault";
const MAX_FILES_PER_ZIP = 200;
const MAX_TOTAL_BYTES = 150 * 1024 * 1024; // 150 MB guard agar aman di Edge Runtime
const SIGNED_URL_EXPIRES_IN = 600; // 10 menit

interface ZipRequestPayload {
  company_id?: string | null;
  tax_year?: number | null;
  period_month?: number | null;
  categories?: string[] | null; // misal ['spt_masa', 'spt_tahunan'] atau semua
  category_group?: "all" | "spt" | "bupot" | "lampiran" | null;
  document_ids?: string[] | null; // opsi unduh hasil filter/seleksi spesifik
  only_latest?: boolean;
  archive_name?: string | null;
}

const CATEGORY_FOLDER_MAP: Record<string, string> = {
  spt_masa: "SPT_Masa",
  spt_tahunan: "SPT_Tahunan",
  bupot_pph21: "Bupot_PPh21",
  bupot_pph23: "Bupot_PPh23",
  bupot_pph4_2: "Bupot_PPh4_2",
  bupot_pph15: "Bupot_PPh15",
  bupot_pph26: "Bupot_PPh26",
  lampiran: "Lampiran",
};

const SPT_CATEGORIES = ["spt_masa", "spt_tahunan"];
const BUPOT_CATEGORIES = [
  "bupot_pph21",
  "bupot_pph23",
  "bupot_pph4_2",
  "bupot_pph15",
  "bupot_pph26",
];

function sanitizeSegment(input: string): string {
  return input
    .trim()
    .replace(/[\\/:*?"<>|]+/g, "-")
    .replace(/\s+/g, "_")
    .replace(/_+/g, "_")
    .slice(0, 80);
}

function jsonResponse(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      ...CORS_HEADERS,
      "Content-Type": "application/json",
    },
  });
}

serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: CORS_HEADERS });
  }

  if (req.method !== "POST") {
    return jsonResponse({ error: "Method not allowed. Use POST." }, 405);
  }

  try {
    const supabaseUrl = Deno.env.get("SUPABASE_URL");
    const supabaseAnonKey = Deno.env.get("SUPABASE_ANON_KEY");
    const supabaseServiceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");

    if (!supabaseUrl || !supabaseAnonKey || !supabaseServiceRoleKey) {
      return jsonResponse(
        { error: "Konfigurasi environment Supabase belum lengkap." },
        500,
      );
    }

    const authHeader = req.headers.get("Authorization");
    if (!authHeader) {
      return jsonResponse({ error: "Unauthorized: Token tidak ditemukan." }, 401);
    }

    // Validasi user dengan anon client + JWT user (menghormati Auth & RLS)
    const userClient = createClient(supabaseUrl, supabaseAnonKey, {
      global: { headers: { Authorization: authHeader } },
    });

    const {
      data: { user },
      error: userError,
    } = await userClient.auth.getUser();

    if (userError || !user) {
      return jsonResponse(
        { error: "Unauthorized: Sesi login tidak valid." },
        401,
      );
    }

    // Admin client untuk membaca file privat & menyimpan ZIP sementara
    const adminClient = createClient(supabaseUrl, supabaseServiceRoleKey);

    const payload = (await req.json()) as ZipRequestPayload;

    let query = adminClient
      .from("tax_documents")
      .select(
        `
        id,
        company_id,
        tax_year,
        period_month,
        category,
        stored_file_name,
        storage_path,
        file_size_bytes,
        revision_number,
        companies (
          id,
          name,
          npwp
        )
      `,
      )
      .eq("is_deleted", false)
      .order("tax_year", { ascending: true })
      .order("period_month", { ascending: true })
      .order("category", { ascending: true })
      .order("stored_file_name", { ascending: true });

    if (payload.document_ids && payload.document_ids.length > 0) {
      query = query.in("id", payload.document_ids);
    } else {
      if (payload.company_id) {
        query = query.eq("company_id", payload.company_id);
      }
      if (payload.tax_year) {
        query = query.eq("tax_year", payload.tax_year);
      }
      if (payload.period_month) {
        query = query.eq("period_month", payload.period_month);
      }
      if (payload.only_latest === true) {
        query = query.eq("is_latest", true);
      }

      if (payload.categories && payload.categories.length > 0) {
        query = query.in("category", payload.categories);
      } else if (payload.category_group === "spt") {
        query = query.in("category", SPT_CATEGORIES);
      } else if (payload.category_group === "bupot") {
        query = query.in("category", BUPOT_CATEGORIES);
      } else if (payload.category_group === "lampiran") {
        query = query.eq("category", "lampiran");
      }
    }

    const { data: docs, error: docsError } = await query;

    if (docsError) {
      return jsonResponse(
        { error: `Gagal membaca metadata dokumen: ${docsError.message}` },
        500,
      );
    }

    if (!docs || docs.length === 0) {
      return jsonResponse(
        { error: "Tidak ada dokumen yang cocok dengan filter yang dipilih." },
        404,
      );
    }

    if (docs.length > MAX_FILES_PER_ZIP) {
      return jsonResponse(
        {
          error:
            `Jumlah file (${docs.length}) melebihi batas maksimum ${MAX_FILES_PER_ZIP} file per ZIP. Silakan persempit filter per tahun atau masa pajak.`,
        },
        400,
      );
    }

    const estimatedBytes = docs.reduce(
      (sum, doc) => sum + Number(doc.file_size_bytes ?? 0),
      0,
    );
    if (estimatedBytes > MAX_TOTAL_BYTES) {
      return jsonResponse(
        {
          error:
            `Total ukuran (${(estimatedBytes / (1024 * 1024)).toFixed(1)} MB) melebihi batas 150 MB per ZIP.`,
        },
        400,
      );
    }

    const zip = new JSZip();
    const usedPaths = new Set<string>();
    let addedFiles = 0;

    for (const doc of docs) {
      const company = Array.isArray(doc.companies)
        ? doc.companies[0]
        : doc.companies;

      const npwpDigits = String(company?.npwp ?? "UNKNOWN").replace(/\D/g, "");
      const companyLabel = sanitizeSegment(
        `${company?.name ?? "PT"}_${npwpDigits}`,
      );
      const yearFolder = String(doc.tax_year);
      const monthFolder = String(doc.period_month).padStart(2, "0");
      const categoryFolder =
        CATEGORY_FOLDER_MAP[doc.category] ?? sanitizeSegment(String(doc.category));

      let fileName = sanitizeSegment(doc.stored_file_name);
      if (doc.revision_number > 0 && !fileName.includes(`REV${doc.revision_number}`)) {
        const dotIdx = fileName.lastIndexOf(".");
        fileName = dotIdx > 0
          ? `${fileName.slice(0, dotIdx)}_REV${doc.revision_number}${fileName.slice(dotIdx)}`
          : `${fileName}_REV${doc.revision_number}`;
      }

      let zipEntryPath =
        `${companyLabel}/${yearFolder}/${monthFolder}/${categoryFolder}/${fileName}`;

      // Hindari duplikasi nama file di dalam ZIP
      if (usedPaths.has(zipEntryPath)) {
        const dotIdx = zipEntryPath.lastIndexOf(".");
        const suffix = `_${String(doc.id).slice(0, 6)}`;
        zipEntryPath = dotIdx > 0
          ? `${zipEntryPath.slice(0, dotIdx)}${suffix}${zipEntryPath.slice(dotIdx)}`
          : `${zipEntryPath}${suffix}`;
      }
      usedPaths.add(zipEntryPath);

      const { data: blob, error: downloadError } = await adminClient.storage
        .from(BUCKET_NAME)
        .download(doc.storage_path);

      if (downloadError || !blob) {
        console.warn(
          `Lewati file ${doc.storage_path}: ${downloadError?.message ?? "kosong"}`,
        );
        continue;
      }

      const arrayBuffer = await blob.arrayBuffer();
      zip.file(zipEntryPath, arrayBuffer);
      addedFiles++;
    }

    if (addedFiles === 0) {
      return jsonResponse(
        { error: "Semua file gagal diambil dari storage privat." },
        500,
      );
    }

    const zipBytes = await zip.generateAsync({
      type: "uint8array",
      compression: "DEFLATE",
      compressionOptions: { level: 6 },
    });

    const timestamp = new Date().toISOString().replace(/[:.]/g, "-");
    const baseName = sanitizeSegment(
      payload.archive_name ||
        `Arsip_Pajak_${payload.tax_year ?? "ALL"}${payload.period_month ? `-${String(payload.period_month).padStart(2, "0")}` : ""}`,
    );
    const zipFileName = `${baseName}_${timestamp}.zip`;
    const zipStoragePath = `_temp_exports/${user.id}/${zipFileName}`;

    const { error: uploadError } = await adminClient.storage
      .from(BUCKET_NAME)
      .upload(zipStoragePath, zipBytes, {
        contentType: "application/zip",
        upsert: true,
      });

    if (uploadError) {
      return jsonResponse(
        { error: `Gagal menyimpan arsip ZIP sementara: ${uploadError.message}` },
        500,
      );
    }

    const { data: signedData, error: signedError } = await adminClient.storage
      .from(BUCKET_NAME)
      .createSignedUrl(zipStoragePath, SIGNED_URL_EXPIRES_IN, {
        download: zipFileName,
      });

    if (signedError || !signedData?.signedUrl) {
      return jsonResponse(
        { error: `Gagal membuat signed download URL: ${signedError?.message}` },
        500,
      );
    }

    // Catat ke audit_logs
    await adminClient.from("audit_logs").insert({
      user_id: user.id,
      user_email: user.email ?? "",
      action: "download_zip",
      company_id: payload.company_id ?? null,
      target_path: zipStoragePath,
      file_count: addedFiles,
      details: {
        tax_year: payload.tax_year ?? null,
        period_month: payload.period_month ?? null,
        category_group: payload.category_group ?? "all",
        only_latest: payload.only_latest ?? false,
        zip_size_bytes: zipBytes.byteLength,
        archive_name: zipFileName,
      },
    });

    return jsonResponse({
      signed_url: signedData.signedUrl,
      file_name: zipFileName,
      file_count: addedFiles,
      zip_size_bytes: zipBytes.byteLength,
      expires_in_seconds: SIGNED_URL_EXPIRES_IN,
    });
  } catch (err) {
    const message = err instanceof Error ? err.message : String(err);
    return jsonResponse({ error: `Internal error: ${message}` }, 500);
  }
});
