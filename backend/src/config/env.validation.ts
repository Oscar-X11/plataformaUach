import { plainToInstance, Transform, Type } from 'class-transformer';
import {
  IsBoolean,
  IsIn,
  IsInt,
  IsOptional,
  IsString,
  Max,
  Min,
  MinLength,
  validateSync,
} from 'class-validator';

const INSECURE_SECRETS = new Set([
  'development-only-secret',
  'change-me',
  'changeme',
  'secret',
]);

const toBoolean = ({ value }: { value: unknown }) =>
  value === true || value === 'true' || value === '1';

export class EnvironmentVariables {
  @IsIn(['development', 'production', 'test'])
  NODE_ENV: 'development' | 'production' | 'test' = 'development';

  @Transform(({ value }) => Number(value))
  @IsInt()
  @Min(1)
  @Max(65535)
  PORT = 4000;

  @IsString()
  DATABASE_URL!: string;

  @IsString()
  @MinLength(32, {
    message:
      'JWT_SECRET debe tener al menos 32 caracteres. Genera uno con: node -e "console.log(require(\'crypto\').randomBytes(48).toString(\'base64url\'))"',
  })
  JWT_SECRET!: string;

  /** Duración de cada token; mientras el usuario esté activo se renueva solo. */
  @IsString()
  JWT_EXPIRES_IN = '8h';

  /** Límite absoluto de una sesión (días desde que se inició). */
  @Type(() => Number)
  @IsInt()
  @Min(1)
  @Max(90)
  SESSION_MAX_DAYS = 14;

  /** Orígenes permitidos para CORS separados por coma. */
  @IsString()
  CORS_ORIGINS = 'http://localhost:3000';

  /** Ruta absoluta o relativa (al directorio de trabajo) de la carpeta storage. */
  @IsOptional()
  @IsString()
  STORAGE_PATH?: string;

  /** true cuando Nginx entrega los archivos mediante X-Accel-Redirect. */
  @Transform(toBoolean)
  @IsBoolean()
  FILES_ACCEL_REDIRECT = false;

  /**
   * Proxies de confianza delante del backend (Express `trust proxy`). 1 = solo
   * Nginx. 2 = Nginx detrás de otro proxy que agrega X-Forwarded-For (p. ej.
   * Tailscale Funnel); así cada visitante tiene su propio límite de peticiones.
   * No subirlo sin ese proxy: el cliente podría falsear su IP.
   */
  @Type(() => Number)
  @IsInt()
  @Min(1)
  @Max(3)
  TRUST_PROXY_HOPS = 1;

  /** true en producción con HTTPS para marcar la cookie como Secure. */
  @Transform(toBoolean)
  @IsBoolean()
  COOKIE_SECURE = false;
}

export function validateEnv(config: Record<string, unknown>) {
  const validated = plainToInstance(EnvironmentVariables, config, {
    exposeDefaultValues: true,
  });
  const errors = validateSync(validated, { skipMissingProperties: false });

  if (errors.length > 0) {
    const details = errors
      .flatMap((error) => Object.values(error.constraints ?? {}))
      .map((message) => `  - ${message}`)
      .join('\n');
    throw new Error(`Configuración de entorno inválida:\n${details}`);
  }

  // Los corchetes angulares delatan el marcador de .env.example sin reemplazar
  // («<generar-secreto-...>»), que mide más de 32 caracteres y es público.
  if (INSECURE_SECRETS.has(validated.JWT_SECRET) || /[<>]/.test(validated.JWT_SECRET)) {
    throw new Error(
      'JWT_SECRET usa un valor inseguro conocido o el marcador de .env.example. Define un secreto aleatorio.',
    );
  }

  // En producción la cookie de sesión solo debe viajar por HTTPS: sin esto, se
  // puede copiar en la red del campus y reutilizar.
  if (validated.NODE_ENV === 'production' && !validated.COOKIE_SECURE) {
    throw new Error(
      'En producción se requiere HTTPS: define COOKIE_SECURE=true y configura los certificados de Nginx (ver README, «HTTPS»).',
    );
  }

  return validated;
}
