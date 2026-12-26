import { withCodexCors } from "../_shared/cors.ts";
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2.58.0";
import { PDFDocument, StandardFonts, rgb } from "npm:pdf-lib@1.17.1";
import fontkit from "npm:@pdf-lib/fontkit@1.1.1";
import { drawArabicText, shapeArabicText } from "npm:naqqash@0.2.0/pdf-lib";

const arabicRegularBytes = await Deno.readFile(
  new URL("./fonts/NotoNaskhArabic-Regular.ttf", import.meta.url),
);
const arabicBoldBytes = await Deno.readFile(
  new URL("./fonts/NotoNaskhArabic-Bold.ttf", import.meta.url),
);

const corsHeaders = {  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-cron-secret",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Vary": "Origin",
};

const encoder = new TextEncoder();
const CRON_SECRET_SHA256 = "105605e726159f72616240e97e6a796586c4d048536542777dc33af994dbef9e";

function hex(bytes: Uint8Array): string {
  return Array.from(bytes, (b) => b.toString(16).padStart(2, "0")).join("");
}

async function matchesCronSecret(value: string): Promise<boolean> {
  const digest = hex(new Uint8Array(await crypto.subtle.digest("SHA-256", encoder.encode(value))));
  let diff = digest.length ^ CRON_SECRET_SHA256.length;
  for (let i = 0; i < Math.max(digest.length, CRON_SECRET_SHA256.length); i++) {
    diff |= (digest.charCodeAt(i) || 0) ^ (CRON_SECRET_SHA256.charCodeAt(i) || 0);
  }
  return diff === 0;
}

function ascii(value: unknown, fallback = "-"): string {
  // Preserve Arabic and Latin text; remove control and unsupported glyphs.
  const raw = String(value ?? "");
  // Noto Naskh covers Arabic plus Latin; discard unsupported symbols so
  // pdf-lib's embedded font never fails on emoji or unrelated scripts.
  const cleaned = raw
    .replace(/[\u0000-\u001F\u007F]/g, " ")
    .replace(/[^\x20-\x7E\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF\uFB50-\uFDFF\uFE70-\uFEFF]/g, " ")
    .replace(/\s+/g, " ")
    .trim();
  return cleaned || fallback;
}

function containsArabic(value: string): boolean {
  return /[\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF\uFB50-\uFDFF\uFE70-\uFEFF]/.test(value);
}

function secretKey(): string {
  const raw = Deno.env.get("SUPABASE_SECRET_KEYS");
  if (raw) {
    const parsed = JSON.parse(raw);
    const key = parsed.default ?? Object.values(parsed)[0];
    if (typeof key === "string" && key.length > 20) return key;
  }
  const legacy = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (legacy) return legacy;
  throw new Error("Supabase server secret key is not configured");
}

async function createPdf(report: Record<string, any>, employeeOnly?: Record<string, any>): Promise<Uint8Array> {
  const pdf = await PDFDocument.create();
  pdf.setTitle(employeeOnly ? "CODEX Employee Performance Report" : "CODEX Owner Weekly Summary");
  pdf.setAuthor("CODEX System");
  pdf.setSubject(employeeOnly ? "Confidential employee performance details for Owner" : "Confidential owner-only team performance report");
  pdf.registerFontkit(fontkit);
  const regular = await pdf.embedFont(StandardFonts.Helvetica);
  const bold = await pdf.embedFont(StandardFonts.HelveticaBold);
  const arabicRegular = await pdf.embedFont(arabicRegularBytes, { subset: false });
  const arabicBold = await pdf.embedFont(arabicBoldBytes, { subset: false });
  const navy = rgb(0.04, 0.10, 0.20);
  const blue = rgb(0.10, 0.36, 0.75);
  const muted = rgb(0.36, 0.41, 0.48);
  const lineColor = rgb(0.86, 0.89, 0.93);
  let page = pdf.addPage([595.28, 841.89]);
  let y = 792;

  const newPage = () => { page = pdf.addPage([595.28, 841.89]); y = 792; };
  const text = (value: unknown, x = 48, size = 10, font = regular, color = navy) => {
    const safe = ascii(value);
    if (y < 62) newPage();
    if (containsArabic(safe)) {
      const selectedFont = font === bold ? arabicBold : arabicRegular;
      const shaped = shapeArabicText(safe);
      const estimatedLines = Math.max(
        1,
        Math.ceil(selectedFont.widthOfTextAtSize(shaped, size) / 500),
      );
      drawArabicText(page, safe, x + 500, y, {
        font: selectedFont,
        size,
        color,
        maxWidth: 500,
        lineHeight: 1.4,
        align: "right",
      });
      y -= size * 1.65 * estimatedLines;
      return;
    }
    page.drawText(safe, { x, y, size, font, color, maxWidth: 500, lineHeight: size * 1.4 });
    y -= size * 1.65;
  };
  const heading = (value: string) => {
    if (y < 100) newPage();
    y -= 7;
    page.drawText(ascii(value), { x: 48, y, size: 14, font: bold, color: blue });
    y -= 23;
    page.drawLine({ start: { x: 48, y: y + 8 }, end: { x: 547, y: y + 8 }, thickness: 0.7, color: lineColor });
  };
  const metric = (label: string, value: unknown) => {
    page.drawText(ascii(label), { x: 54, y, size: 9, font: regular, color: muted });
    page.drawText(ascii(value), { x: 420, y, size: 10, font: bold, color: navy });
    y -= 19;
  };

  page.drawRectangle({ x: 0, y: 740, width: 595.28, height: 101.89, color: navy });
  page.drawText("CODEX", { x: 48, y: 795, size: 25, font: bold, color: rgb(1, 1, 1) });
  page.drawText(employeeOnly ? "EMPLOYEE PERFORMANCE REPORT" : "OWNER WEEKLY SUMMARY", { x: 48, y: 770, size: 11, font: bold, color: rgb(0.76, 0.86, 1) });
  page.drawText("OWNER CONFIDENTIAL", { x: 395, y: 798, size: 8, font: bold, color: rgb(0.76, 0.86, 1) });
  y = 715;

  text("Reporting period: " + ascii(report.period_start) + " to " + ascii(report.period_end), 48, 11, bold);
  text("Generated: " + new Date().toISOString(), 48, 8, regular, muted);
  if (!employeeOnly) {
    const summary = report.report_payload?.summary ?? {};
    heading("COMPANY OVERVIEW");
    metric("Active non-owner accounts", summary.active_employees ?? 0);
    metric("New clients created", summary.new_clients ?? 0);
    metric("CRM activities logged", summary.client_activities ?? 0);
    metric("Tasks completed", summary.completed_tasks ?? 0);
    metric("Open overdue tasks", summary.overdue_open_tasks ?? 0);
    metric("Present employee-days", summary.present_employee_days ?? 0);
    metric("Late employee-days", summary.late_employee_days ?? 0);
    metric("Recorded absences", summary.recorded_absences ?? 0);
    metric("Excused employee-days", summary.excused_employee_days ?? 0);
  }

  heading(employeeOnly ? "INDIVIDUAL PERFORMANCE" : "EMPLOYEE PERFORMANCE");
  const employees = employeeOnly ? [employeeOnly] : (Array.isArray(report.report_payload?.employees) ? report.report_payload.employees : []);
  if (!employees.length) text("No employee activity data was available for this period.");
  for (const employee of employees) {
    if (y < 150) newPage();
    const uid = String(employee.employee_uid ?? "");
    const displayName = ascii(employee.employee_name, "Employee " + uid.slice(0, 8));
    text(displayName, 48, 11, bold, navy);
    text(ascii(employee.role), 48, 8, regular, muted);
    text(ascii(employee.job_title, "Role not set"), 48, 8, regular, muted);
    metric("Clients added", employee.clients_added ?? 0);
    metric("CRM activities", employee.client_activities ?? 0);
    metric("Tasks assigned", employee.tasks_assigned ?? 0);
    metric("Tasks completed", employee.tasks_completed ?? 0);
    metric("Overdue tasks", employee.tasks_overdue ?? 0);
    metric("Attendance days recorded", employee.attendance_days_recorded ?? 0);
    metric("Present days", employee.attendance_present_days ?? 0);
    metric("Late days", employee.attendance_late_days ?? 0);
    metric("Recorded absences", employee.attendance_absent_days ?? 0);
    metric("Excused days", employee.attendance_excused_days ?? 0);
    const targets = Array.isArray(employee.weekly_targets) ? employee.weekly_targets : [];
    if (targets.length) {
      text("Weekly targets (actual / target):", 54, 9, bold, blue);
      for (const target of targets) {
        text(ascii(target.metric_label) + ": " + ascii(target.actual_value ?? 0) + " / " + ascii(target.target_value ?? 0) + " " + ascii(target.unit), 68, 8);
      }
    }
    y -= 8;
  }

  heading("REPORT NOTES");
  text("This report is generated from records stored in CODEX Supabase. Missing activity records are not treated as completed work.", 48, 9, regular, muted);
  text("Financial figures are intentionally excluded from this operational report.", 48, 9, regular, muted);

  const pages = pdf.getPages();
  pages.forEach((p, index) => {
    p.drawText("CODEX SYSTEM  |  CONFIDENTIAL  |  Page " + (index + 1) + " of " + pages.length, {
      x: 48, y: 24, size: 7, font: regular, color: muted,
    });
  });
  return await pdf.save();
}

Deno.serve((req: Request) => withCodexCors(req, async () => {
  if (req.method !== "POST") return new Response("Method not allowed", { status: 405, headers: corsHeaders });

  const uploadedPaths: string[] = [];
  let oldPaths: string[] = [];
  let metadataSwapped = false;
  let storageAdmin: ReturnType<typeof createClient<any>> | null = null;

  try {
    const url = Deno.env.get("SUPABASE_URL");
    if (!url) throw new Error("SUPABASE_URL is not configured");
    const body = await req.json().catch(() => ({}));
    const cronSecret = req.headers.get("x-cron-secret") ?? "";
    const isCron = cronSecret.length > 20 && await matchesCronSecret(cronSecret);
    const serverKey = secretKey();
    const admin = createClient(url, serverKey, { auth: { persistSession: false, autoRefreshToken: false } });
    storageAdmin = admin;

    let reportId: string | null = typeof body.report_id === "string" ? body.report_id : null;
    if (!isCron) {
      const authorization = req.headers.get("Authorization") ?? req.headers.get("authorization");
      if (!authorization?.startsWith("Bearer ")) {
        return new Response(JSON.stringify({ error: "Owner authentication required" }), { status: 401, headers: { ...corsHeaders, "Content-Type": "application/json" } });
      }
      const token = authorization.slice(7);
      const { data: authData, error: authError } = await admin.auth.getUser(token);
      if (authError || !authData.user) {
        return new Response(JSON.stringify({ error: "Invalid session" }), { status: 401, headers: { ...corsHeaders, "Content-Type": "application/json" } });
      }
      const { data: account, error: accountError } = await admin
        .from("app_users").select("role,is_active")
        .eq("firebase_uid", authData.user.id).maybeSingle();
      if (accountError || !account || account.role !== "owner" || account.is_active !== true) {
        return new Response(JSON.stringify({ error: "Owner access only" }), { status: 403, headers: { ...corsHeaders, "Content-Type": "application/json" } });
      }
    }

    let query = admin.from("weekly_owner_reports").select("*").eq("pdf_status", "pending").order("generated_at", { ascending: false }).limit(1);
    if (reportId) query = admin.from("weekly_owner_reports").select("*").eq("id", reportId).limit(1);
    const { data: reports, error: reportError } = await query;
    if (reportError) throw reportError;
    const report = reports?.[0];
    if (!report) return new Response(JSON.stringify({ message: "No pending report found" }), { headers: { ...corsHeaders, "Content-Type": "application/json" } });

    const basePath = report.period_start + "_" + report.period_end + "/" + report.id;
    const runPath = basePath + "/runs/" + crypto.randomUUID();
    const employees = Array.isArray(report.report_payload?.employees) ? report.report_payload.employees : [];

    const { data: previousFiles, error: previousFilesError } = await admin
      .from("weekly_owner_report_files")
      .select("storage_path")
      .eq("report_id", report.id);
    if (previousFilesError) throw previousFilesError;
    oldPaths = [...new Set([
      ...(previousFiles ?? []).map((row) => row.storage_path).filter((value): value is string => typeof value === "string"),
      ...(typeof report.pdf_storage_path === "string" ? [report.pdf_storage_path] : []),
    ])];

    const fileRows: Record<string, unknown>[] = [];
    for (const employee of employees) {
      const uid = String(employee.employee_uid ?? "");
      if (!uid) continue;
      const employeeBytes = await createPdf(report, employee);
      const employeePath = runPath + "/employees/" + uid + ".pdf";
      const { error: employeeUploadError } = await admin.storage.from("owner-weekly-reports").upload(employeePath, employeeBytes, {
        contentType: "application/pdf", cacheControl: "3600", upsert: false,
      });
      if (employeeUploadError) throw employeeUploadError;
      uploadedPaths.push(employeePath);
      fileRows.push({
        employee_uid: uid, file_type: "employee",
        storage_path: employeePath, pdf_status: "generated",
      });
    }

    const ownerBytes = await createPdf(report);
    const ownerPath = runPath + "/owner-summary.pdf";
    const { error: ownerUploadError } = await admin.storage.from("owner-weekly-reports").upload(ownerPath, ownerBytes, {
      contentType: "application/pdf", cacheControl: "3600", upsert: false,
    });
    if (ownerUploadError) throw ownerUploadError;
    uploadedPaths.push(ownerPath);
    fileRows.push({
      employee_uid: null, file_type: "aggregate",
      storage_path: ownerPath, pdf_status: "generated",
    });

    const { error: replaceError } = await admin.rpc("replace_weekly_owner_report_files", {
      p_report_id: report.id,
      p_files: fileRows,
      p_owner_path: ownerPath,
    });
    if (replaceError) throw replaceError;
    metadataSwapped = true;

    // The metadata now points at the complete new run. Old objects are cleanup-only;
    // a cleanup failure must not invalidate the successfully generated report.
    if (oldPaths.length) {
      const { error: cleanupError } = await admin.storage.from("owner-weekly-reports").remove(oldPaths);
      if (cleanupError) console.error("Previous weekly report object cleanup failed", cleanupError);
    }

    await admin.from("notifications").update({
      body: "تم إنشاء تقرير CODEX الأسبوعي بصيغة PDF. افتح صفحة التقارير داخل حساب Owner لتنزيله."
    }).eq("related_entity_type", "weekly_owner_report").eq("related_entity_id", report.id);

    return new Response(JSON.stringify({ success: true, report_id: report.id, pdf_storage_path: ownerPath, pdf_status: "generated" }), {
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  } catch (error) {
    if (!metadataSwapped && uploadedPaths.length) {
      try {
        if (storageAdmin) {
          const { error: cleanupError } = await storageAdmin.storage.from("owner-weekly-reports").remove(uploadedPaths);
          if (cleanupError) console.error("Failed to clean incomplete weekly report upload", cleanupError);
        }
      } catch (cleanupError) {
        console.error("Failed to clean incomplete weekly report upload", cleanupError);
      }
    }
    console.error("generate-owner-weekly-pdf failed", error);
    return new Response(JSON.stringify({ error: error instanceof Error ? error.message : "Unexpected error" }), {
      status: 500, headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }
}, ["x-cron-secret"]));
