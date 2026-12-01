/**
 * Reglas de la importación de cuentas desde Excel:
 * - alumnos: columnas matricula, nombre, ap_pat, ap_mat;
 * - docentes: columnas numero_empleado, nombre, ap_pat, ap_mat.
 * Funciones puras para poder probarlas sin base de datos.
 */
import { normalizeUsername } from '../auth/dto/fields';

interface NameColumns {
  /** Fila del Excel (para señalar errores). */
  line: number;
  nombre: string;
  apPat: string;
  apMat: string;
}

export interface StudentImportInput extends NameColumns {
  matricula: string;
}

export interface TeacherImportInput extends NameColumns {
  numeroEmpleado: string;
}

export type ImportStatus = 'new' | 'exists' | 'error' | 'created';

export interface ImportRow {
  line: number;
  username: string;
  fullName: string;
  status: ImportStatus;
  error?: string;
  /** Solo en las filas creadas, para que el admin pueda repartirla. */
  initialPassword?: string;
}

/** Las matrículas de la universidad son solo dígitos. */
const MATRICULA = /^\d{3,30}$/;
/** Número de empleado: mismas reglas que el alta de personal (UsernameField). */
const EMPLOYEE_NUMBER = /^[A-Z0-9-]{3,30}$/;

const collapse = (value: string) => value.trim().replace(/\s+/g, ' ');

/** Minúsculas, sin acentos ni signos: "José" → "jose", "Ma." → "ma". */
const plain = (value: string) =>
  value
    .normalize('NFD')
    .replace(/[̀-ͯ]/g, '')
    .toLowerCase()
    .replace(/[^a-z]/g, '');

/** Partículas que van en minúscula dentro de un nombre: «Teresa de Jesús», «Juan de la Cruz». */
const PARTICLES = new Set(['de', 'del', 'la', 'las', 'los', 'y', 'e', 'van', 'von', 'di', 'da']);

/**
 * «JESÚS RAÚL DE LA CRUZ» → «Jesús Raúl de la Cruz». Solo cambia los nombres
 * escritos todo en mayúsculas o todo en minúsculas; uno ya capitalizado
 * («María McDonald») se respeta tal cual.
 */
export function properName(value: string) {
  const upper = value.toLocaleUpperCase('es-MX');
  const lower = value.toLocaleLowerCase('es-MX');
  if (value !== upper && value !== lower) return value;
  const capitalize = (part: string) => part.charAt(0).toLocaleUpperCase('es-MX') + part.slice(1);
  return lower
    .split(' ')
    .map((word, i) =>
      i > 0 && PARTICLES.has(word)
        ? word
        : // «maría-josé» → «María-José», «o'brien» → «O'Brien»
          word.split(/(?<=[-'’])/).map(capitalize).join(''),
    )
    .join(' ');
}

// Contraseña inicial: users.service la fija y se entrega en el CSV de
// credenciales. DEMOSTRACIÓN (temporal): hoy es la matrícula o el número de
// empleado; antes de usar la plataforma con personas reales debe volver a ser
// aleatoria.

interface IdRules {
  /** «La matrícula», «El número de empleado»… para los mensajes. */
  label: string;
  /** «Matrícula repetida», «Número de empleado repetido». */
  repeated: string;
  pattern: RegExp;
  invalid: string;
}

function prepareRows(rows: (NameColumns & { id: string })[], rules: IdRules): ImportRow[] {
  const seen = new Map<string, number>();
  return rows.map((row) => {
    const username = row.id;
    const fullName = properName([row.nombre, row.apPat, row.apMat].map(collapse).filter(Boolean).join(' '));
    const base = { line: row.line, username, fullName };
    const fail = (error: string): ImportRow => ({ ...base, status: 'error', error });

    if (!username) return fail(`Falta ${rules.label.toLowerCase()}`);
    if (!rules.pattern.test(username)) return fail(rules.invalid);
    if (!collapse(row.nombre)) return fail('Falta el nombre');
    if (!plain(collapse(row.nombre).split(' ')[0])) return fail('El nombre no tiene letras válidas');
    if (!collapse(row.apPat)) return fail('Falta el apellido paterno');
    if (fullName.length > 150) return fail('El nombre completo es demasiado largo');

    const firstLine = seen.get(username);
    if (firstLine !== undefined) return fail(`${rules.repeated} (ya aparece en la fila ${firstLine})`);
    seen.set(username, row.line);

    return { ...base, status: 'new' };
  });
}

/** Valida y normaliza las filas de alumnos; marca vacías, inválidas y repetidas dentro del archivo. */
export function prepareStudentRows(rows: StudentImportInput[]): ImportRow[] {
  return prepareRows(
    rows.map((row) => ({ ...row, id: row.matricula.trim() })),
    {
      label: 'La matrícula',
      repeated: 'Matrícula repetida',
      pattern: MATRICULA,
      invalid: 'La matrícula solo debe tener números',
    },
  );
}

/** Igual que los alumnos, con el número de empleado en mayúsculas (como al iniciar sesión). */
export function prepareTeacherRows(rows: TeacherImportInput[]): ImportRow[] {
  return prepareRows(
    rows.map((row) => ({ ...row, id: normalizeUsername(row.numeroEmpleado) })),
    {
      label: 'El número de empleado',
      repeated: 'Número de empleado repetido',
      pattern: EMPLOYEE_NUMBER,
      invalid: 'El número de empleado solo admite letras, números y guiones (3 a 30)',
    },
  );
}

export function summarize(rows: ImportRow[]) {
  const count = (status: ImportStatus) => rows.filter((row) => row.status === status).length;
  return { new: count('new'), created: count('created'), exists: count('exists'), errors: count('error') };
}
