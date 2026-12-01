"use client";

import { useRef, useState } from "react";
import { CircleCheck, Download, FileSpreadsheet, LoaderCircle, Upload, X } from "lucide-react";
import { CARD } from "@/components/dashboard/tone";
import { CareerSelect } from "@/components/admin/CareerSelect";
import { FormAlert } from "@/components/ui/form";
import { BTN_GHOST, BTN_PRIMARY, BTN_SECONDARY } from "@/components/ui/styles";
import type { CareerOption } from "@/lib/academic";
import { api, ApiError } from "@/lib/api";

export type ImportKind = "students" | "teachers";

/** Fila leída del Excel. `id` es la matrícula o el número de empleado. */
interface ImportInput {
  line: number;
  id: string;
  nombre: string;
  apPat: string;
  apMat: string;
}

interface ImportRow {
  line: number;
  username: string;
  fullName: string;
  status: "new" | "exists" | "error" | "created";
  error?: string;
  initialPassword?: string;
}

interface ImportResult {
  rows: ImportRow[];
  summary: { new: number; created: number; exists: number; errors: number };
}

/** Cuentas por petición al importar (el backend acepta hasta 100). */
const CHUNK = 100;

/** Lo que cambia entre alumnos y docentes. */
const KIND = {
  students: {
    endpoint: "/users/import-students",
    idField: "matricula",
    idHeaders: ["matricula"],
    idColumn: "matricula",
    columns: "matricula, nombre, ap_pat, ap_mat",
    plural: "alumnos",
    singular: "alumno",
    file: "alumnos-importados",
    password: "su matrícula",
  },
  teachers: {
    endpoint: "/users/import-teachers",
    idField: "numeroEmpleado",
    idHeaders: ["numeroempleado", "numempleado", "noempleado", "numerodeempleado", "empleado"],
    idColumn: "numero_empleado",
    columns: "numero_empleado, nombre, ap_pat, ap_mat",
    plural: "docentes",
    singular: "docente",
    file: "docentes-importados",
    password: "su número de empleado",
  },
} as const;

/** Encabezados aceptados por columna (sin acentos, minúsculas, sin espacios ni guiones). */
const NAME_COLUMNS = {
  nombre: ["nombre", "nombres"],
  apPat: ["appat", "apellidopaterno", "paterno"],
  apMat: ["apmat", "apellidomaterno", "materno"],
};

/** Fila con el nombre de campo que espera el backend (matricula o numeroEmpleado). */
const toBody = (kind: ImportKind, row: ImportInput) => ({
  line: row.line,
  [KIND[kind].idField]: row.id,
  nombre: row.nombre,
  apPat: row.apPat,
  apMat: row.apMat,
});

const headerKey = (value: unknown) =>
  String(value ?? "")
    .normalize("NFD")
    .replace(/[̀-ͯ]/g, "")
    .toLowerCase()
    .replace(/[^a-z]/g, "");

const cell = (value: unknown) => (value === null || value === undefined ? "" : String(value).trim());

/**
 * Lee la primera hoja del Excel. Si la primera fila tiene encabezados, las
 * columnas se buscan por nombre; si ninguna celda es un encabezado conocido,
 * se toma el archivo sin encabezados, en el orden id, nombre, ap_pat, ap_mat.
 */
async function readAccounts(kind: ImportKind, file: File): Promise<ImportInput[]> {
  const { readSheet } = await import("read-excel-file/browser");
  // parseNumber devuelve el texto tal cual: la matrícula no se convierte en número.
  const data = await readSheet<string>(file, { parseNumber: (text) => text, trim: true });
  const keys = (data[0] ?? []).map(headerKey);
  const columns: Record<keyof Omit<ImportInput, "line">, readonly string[]> = {
    id: KIND[kind].idHeaders,
    ...NAME_COLUMNS,
  };
  const known = Object.values(columns).flat();
  const hasHeader = keys.some((key) => known.includes(key));

  const index = { id: 0, nombre: 1, apPat: 2, apMat: 3 } as Record<keyof typeof columns, number>;
  if (hasHeader) {
    const missing: string[] = [];
    for (const [field, names] of Object.entries(columns) as [keyof typeof columns, readonly string[]][]) {
      index[field] = keys.findIndex((key) => names.includes(key));
      if (index[field] === -1 && field !== "apMat") missing.push(field === "id" ? KIND[kind].idColumn : names[0]);
    }
    if (missing.length) {
      throw new Error(
        `No encontré las columnas: ${missing.join(", ")}. La primera fila debe tener ${KIND[kind].columns}.`,
      );
    }
  } else if ((data[0]?.length ?? 0) < 3) {
    throw new Error(
      `No reconozco las columnas. Pon en la primera fila los encabezados ${KIND[kind].columns}, o deja los datos en ese orden desde la columna A.`,
    );
  }

  const body = hasHeader ? data.slice(1) : data;
  const firstLine = hasHeader ? 2 : 1; // número de fila en Excel, para señalar errores
  return body
    .map((row, i) => ({
      line: i + firstLine,
      id: cell(row[index.id]),
      nombre: cell(row[index.nombre]),
      apPat: cell(row[index.apPat]),
      apMat: index.apMat === -1 ? "" : cell(row[index.apMat]),
    }))
    .filter((row) => row.id || row.nombre || row.apPat || row.apMat);
}

/** CSV con BOM para que Excel respete los acentos. */
function downloadCredentials(kind: ImportKind, rows: ImportRow[]) {
  const quote = (value: string) => `"${value.replace(/"/g, '""')}"`;
  const lines = [
    `${KIND[kind].idColumn},nombre,contrasena_inicial`,
    ...rows.map((row) => [row.username, row.fullName, row.initialPassword ?? ""].map(quote).join(",")),
  ];
  const blob = new Blob(["﻿" + lines.join("\r\n")], { type: "text/csv;charset=utf-8" });
  const url = URL.createObjectURL(blob);
  const link = document.createElement("a");
  link.href = url;
  link.download = `${KIND[kind].file}-${new Date().toISOString().slice(0, 10)}.csv`;
  link.click();
  URL.revokeObjectURL(url);
}

function Stat({ value, label, tone }: { value: number; label: string; tone: string }) {
  return (
    <div className={`rounded-xl px-4 py-3 ${tone}`}>
      <p className="text-2xl font-semibold tabular-nums">{value}</p>
      <p className="text-xs">{label}</p>
    </div>
  );
}

export function AccountImport({
  kind,
  careers,
  onClose,
  onImported,
}: {
  kind: ImportKind;
  careers: CareerOption[];
  onClose: () => void;
  onImported: () => void;
}) {
  const text = KIND[kind];
  const fileRef = useRef<HTMLInputElement>(null);
  const [fileName, setFileName] = useState<string | null>(null);
  const [inputs, setInputs] = useState<ImportInput[]>([]);
  const [preview, setPreview] = useState<ImportResult | null>(null);
  const [created, setCreated] = useState<ImportRow[] | null>(null);
  const [busy, setBusy] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [careerId, setCareerId] = useState("");

  async function pick(file: File | undefined) {
    if (!file) return;
    setFileName(file.name);
    setPreview(null);
    setCreated(null);
    setError(null);
    setBusy("Leyendo el archivo…");
    try {
      const rows = await readAccounts(kind, file);
      if (rows.length === 0) throw new Error(`El archivo no tiene ${text.plural} debajo de los encabezados.`);
      setInputs(rows);
      setBusy(`Revisando ${rows.length} ${text.plural}…`);
      setPreview(
        await api<ImportResult>(text.endpoint, {
          method: "POST",
          body: { rows: rows.map((row) => toBody(kind, row)), dryRun: true },
        }),
      );
    } catch (caught) {
      setError(
        caught instanceof ApiError || caught instanceof Error
          ? caught.message
          : "No se pudo leer el archivo. Asegúrate de que sea un Excel (.xlsx).",
      );
    } finally {
      setBusy(null);
      if (fileRef.current) fileRef.current.value = "";
    }
  }

  async function confirm() {
    if (!preview) return;
    const pending = new Set(preview.rows.filter((row) => row.status === "new").map((row) => row.line));
    const rows = inputs.filter((row) => pending.has(row.line));
    const done: ImportRow[] = [];
    setError(null);
    try {
      for (let start = 0; start < rows.length; start += CHUNK) {
        setBusy(`Creando cuentas… ${start} de ${rows.length}`);
        const chunk = rows.slice(start, start + CHUNK).map((row) => toBody(kind, row));
        const result = await api<ImportResult>(text.endpoint, {
          method: "POST",
          body: kind === "students" ? { rows: chunk, careerId: careerId || undefined } : { rows: chunk },
        });
        done.push(...result.rows.filter((row) => row.status === "created"));
      }
      setCreated(done);
    } catch (caught) {
      const reason = caught instanceof ApiError ? caught.message : "Error de conexión.";
      setError(
        `${reason} Se crearon ${done.length} de ${rows.length} cuentas. Vuelve a subir el archivo para continuar: las que ya se crearon se omiten.`,
      );
      if (done.length) setCreated(done);
    } finally {
      setBusy(null);
      onImported();
    }
  }

  const errors = preview?.rows.filter((row) => row.status === "error") ?? [];
  const sample = preview?.rows.filter((row) => row.status === "new").slice(0, 5) ?? [];

  return (
    <section className={`${CARD} space-y-4 p-5`}>
      <div className="flex items-start justify-between gap-3">
        <div>
          <h2 className="text-base font-semibold text-uach-ink">Importar {text.plural} desde Excel</h2>
          <p className="mt-1 text-sm text-uach-ink/75">
            Columnas, en este orden: <span className="font-mono text-xs">{text.columns}</span>. La fila de encabezados es
            opcional.{" "}
            {kind === "students"
              ? "Si todo el archivo es de una carrera, elígela al confirmar; si no, asígnala después desde la lista."
              : "El apellido materno es opcional. Los docentes entran sin clases: las crean ellos al entrar."}
          </p>
        </div>
        <button
          type="button"
          onClick={onClose}
          aria-label="Cerrar importación"
          className="press grid h-10 w-10 shrink-0 place-items-center rounded-xl text-uach-ink/75 hover:bg-uach-canvas"
        >
          <X className="h-4 w-4" aria-hidden />
        </button>
      </div>

      <FormAlert
        tone="info"
        message={`Versión de demostración: la contraseña inicial de cada ${text.singular} es ${text.password}. Al entrar por primera vez, la plataforma le pedirá cambiarla.`}
      />

      {!created && (
        <div className="flex flex-col gap-3 sm:flex-row sm:items-center">
          <input
            ref={fileRef}
            id={`${kind}-file`}
            type="file"
            accept=".xlsx,application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"
            className="sr-only"
            onChange={(event) => pick(event.target.files?.[0])}
          />
          <label htmlFor={`${kind}-file`} className={`${BTN_SECONDARY} cursor-pointer`} aria-disabled={Boolean(busy)}>
            <Upload className="h-4 w-4" strokeWidth={1.75} aria-hidden />
            {fileName ? "Elegir otro archivo" : "Elegir archivo .xlsx"}
          </label>
          {fileName && (
            <span className="flex min-w-0 items-center gap-2 text-sm text-uach-ink/75">
              <FileSpreadsheet className="h-4 w-4 shrink-0 text-uach-emerald" strokeWidth={1.75} aria-hidden />
              <span className="truncate">{fileName}</span>
            </span>
          )}
        </div>
      )}

      {busy && (
        <p role="status" className="flex items-center gap-2 text-sm text-uach-ink/75">
          <LoaderCircle className="h-4 w-4 animate-spin" aria-hidden /> {busy}
        </p>
      )}
      {error && <FormAlert message={error} />}

      {preview && !created && !busy && (
        <div className="space-y-4">
          <div className="grid grid-cols-3 gap-2">
            <Stat value={preview.summary.new} label="Cuentas nuevas" tone="bg-uach-emerald/10 text-uach-emerald" />
            <Stat value={preview.summary.exists} label="Ya tienen cuenta (se omiten)" tone="bg-uach-canvas text-uach-ink/75" />
            <Stat value={preview.summary.errors} label="Con errores (se omiten)" tone={errors.length ? "bg-red-50 text-red-700" : "bg-uach-canvas text-uach-ink/75"} />
          </div>

          {errors.length > 0 && (
            <div>
              <h3 className="mb-2 text-sm font-semibold text-uach-ink">Filas con errores</h3>
              <ul className="max-h-60 divide-y divide-uach-ink/[0.06] overflow-y-auto rounded-xl ring-1 ring-uach-ink/10">
                {errors.map((row) => (
                  <li key={row.line} className="flex gap-3 px-3 py-2 text-sm">
                    <span className="w-16 shrink-0 tabular-nums text-uach-ink/60">Fila {row.line}</span>
                    <span className="min-w-0 flex-1">
                      <span className="block truncate text-uach-ink">{row.fullName || row.username || "(vacía)"}</span>
                      <span className="block text-xs text-red-700">{row.error}</span>
                    </span>
                  </li>
                ))}
              </ul>
              <p className="mt-2 text-xs text-uach-ink/75">Puedes corregirlas en el Excel y volver a subirlo después.</p>
            </div>
          )}

          {sample.length > 0 && (
            <div>
              <h3 className="mb-2 text-sm font-semibold text-uach-ink">Así quedarán (primeros {sample.length})</h3>
              <ul className="divide-y divide-uach-ink/[0.06] rounded-xl ring-1 ring-uach-ink/10">
                {sample.map((row) => (
                  <li key={row.line} className="flex justify-between gap-3 px-3 py-2 text-sm">
                    <span className="min-w-0 truncate text-uach-ink">{row.fullName}</span>
                    <span className="shrink-0 tabular-nums text-uach-ink/75">{row.username}</span>
                  </li>
                ))}
              </ul>
            </div>
          )}

          {kind === "students" && preview.summary.new > 0 && (
            <div className="sm:max-w-md">
              <label htmlFor="import-career" className="mb-1.5 block text-sm font-medium text-uach-ink">
                Carrera de los alumnos nuevos <span className="font-normal text-uach-ink/60">(opcional)</span>
              </label>
              <CareerSelect id="import-career" careers={careers} value={careerId} onChange={setCareerId} placeholder="Asignar después" />
            </div>
          )}

          <div className="flex flex-col-reverse gap-2 sm:flex-row sm:justify-end">
            <button type="button" onClick={onClose} className={BTN_GHOST}>Cancelar</button>
            <button type="button" disabled={preview.summary.new === 0} onClick={confirm} className={BTN_PRIMARY}>
              Crear {preview.summary.new} {preview.summary.new === 1 ? "cuenta" : "cuentas"}
            </button>
          </div>
        </div>
      )}

      {created && !busy && (
        <div className="space-y-4">
          <p className="flex items-center gap-2 text-sm font-medium text-uach-emerald">
            <CircleCheck className="h-5 w-5" strokeWidth={1.75} aria-hidden />
            Se crearon {created.length} {created.length === 1 ? "cuenta" : "cuentas"} de {text.singular}.
          </p>
          <p className="text-sm text-uach-ink/75">
            Descarga la lista para repartir las contraseñas iniciales. Guárdala en un lugar seguro y bórrala cuando ya no
            la necesites: no se podrá volver a descargar.
          </p>
          <div className="flex flex-col-reverse gap-2 sm:flex-row sm:justify-end">
            <button type="button" onClick={onClose} className={BTN_GHOST}>Cerrar</button>
            <button type="button" disabled={created.length === 0} onClick={() => downloadCredentials(kind, created)} className={BTN_PRIMARY}>
              <Download className="h-4 w-4" strokeWidth={1.75} aria-hidden />
              Descargar lista (CSV)
            </button>
          </div>
        </div>
      )}
    </section>
  );
}
