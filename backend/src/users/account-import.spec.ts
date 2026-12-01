import { BadRequestException } from '@nestjs/common';
import * as bcrypt from 'bcrypt';
import { SessionStateService } from '../auth/session-state.service';
import { PrismaService } from '../database/prisma.service';
import { ImportStudentRowDto, ImportTeacherRowDto } from './dto/users.dto';
import { prepareStudentRows, prepareTeacherRows } from './account-import';
import { UsersService } from './users.service';

jest.mock('bcrypt', () => ({
  hash: jest.fn(async (value: string) => `hash:${value}`),
  hashSync: jest.fn(() => 'dummy'),
}));

const row = (line: number, matricula: string, nombre = 'Oscar', apPat = 'Pérez', apMat = 'López'): ImportStudentRowDto => ({
  line,
  matricula,
  nombre,
  apPat,
  apMat,
});

describe('prepareStudentRows', () => {
  it('arma el nombre completo y acepta apellido materno vacío', () => {
    const [result] = prepareStudentRows([row(2, ' 500525123 ', 'Oscar', ' Pérez ', '')]);
    expect(result).toEqual({ line: 2, username: '500525123', fullName: 'Oscar Pérez', status: 'new' });
  });

  it('señala matrícula inválida, datos faltantes y repetidas', () => {
    const results = prepareStudentRows([
      row(2, ''),
      row(3, 'A123'),
      row(4, '500525123', ''),
      row(5, '500525124', 'Oscar', ''),
      row(6, '500525125'),
      row(7, '500525125'),
    ]);
    expect(results.map((r) => r.status)).toEqual(['error', 'error', 'error', 'error', 'new', 'error']);
    expect(results[5].error).toContain('fila 6');
  });
});

const teacher = (line: number, numeroEmpleado: string, nombre = 'Laura', apPat = 'Ríos', apMat = ''): ImportTeacherRowDto => ({
  line,
  numeroEmpleado,
  nombre,
  apPat,
  apMat,
});

describe('prepareTeacherRows', () => {
  it('pasa el número de empleado a mayúsculas, como al iniciar sesión', () => {
    const [result] = prepareTeacherRows([teacher(2, ' d-1001 ')]);
    expect(result).toEqual({ line: 2, username: 'D-1001', fullName: 'Laura Ríos', status: 'new' });
  });

  it('señala números inválidos, datos faltantes y repetidos (sin importar mayúsculas)', () => {
    const results = prepareTeacherRows([
      teacher(2, ''),
      teacher(3, 'D 1001'),
      teacher(4, 'AB'),
      teacher(5, 'D1002', ''),
      teacher(6, 'D1003', 'Laura', ''),
      teacher(7, 'd1004'),
      teacher(8, 'D1004'),
    ]);
    expect(results.map((r) => r.status)).toEqual(['error', 'error', 'error', 'error', 'error', 'new', 'error']);
    expect(results[0].error).toBe('Falta el número de empleado');
    expect(results[6].error).toContain('fila 7');
  });
});

describe('UsersService.importStudents', () => {
  const findMany = jest.fn();
  const createMany = jest.fn();
  const updateMany = jest.fn();
  const findCareer = jest.fn().mockResolvedValue({ id: 'isc', facultyId: 'fing' });
  const service = new UsersService({
    user: { findMany, createMany, updateMany },
    career: { findUnique: findCareer },
  } as unknown as PrismaService, { forget: jest.fn() } as unknown as SessionStateService);

  beforeEach(() => {
    findMany.mockReset().mockResolvedValue([{ username: '500525124' }]);
    createMany.mockReset().mockResolvedValue({ count: 1 });
  });

  it('la vista previa no crea cuentas y marca las que ya existen', async () => {
    const result = await service.importStudents({ rows: [row(2, '500525123'), row(3, '500525124')], dryRun: true });
    expect(result.summary).toEqual({ new: 1, created: 0, exists: 1, errors: 0 });
    expect(result.rows[0].initialPassword).toBeUndefined();
    expect(createMany).not.toHaveBeenCalled();
  });

  it('crea solo las nuevas, con contraseña cifrada y cambio obligatorio', async () => {
    const result = await service.importStudents({ rows: [row(2, '500525123'), row(3, '500525124')] });
    expect(result.summary).toEqual({ new: 0, created: 1, exists: 1, errors: 0 });
    const password = result.rows[0].initialPassword!;
    // DEMOSTRACIÓN (temporal): la contraseña inicial es la matrícula.
    expect(password).toBe('500525123');
    expect(bcrypt.hash).toHaveBeenCalledWith(password, expect.any(Number));
    expect(createMany).toHaveBeenCalledWith({
      data: [
        {
          username: '500525123',
          fullName: 'Oscar Pérez López',
          role: 'STUDENT',
          passwordHash: `hash:${password}`,
          mustChangePassword: true,
          careerId: null,
          facultyId: null,
        },
      ],
      skipDuplicates: true,
    });
  });

  it('asigna a los nuevos la carrera elegida (y su facultad)', async () => {
    await service.importStudents({ rows: [row(2, '500525123')], careerId: 'isc' });
    expect(createMany.mock.calls[0][0].data[0]).toMatchObject({ careerId: 'isc', facultyId: 'fing' });
  });

  it('asigna la carrera solo a alumnos', async () => {
    updateMany.mockResolvedValueOnce({ count: 2 });
    await expect(service.assignCareer({ userIds: ['a', 'b', 'd'], careerId: 'isc' })).resolves.toEqual({ updated: 2 });
    expect(updateMany).toHaveBeenCalledWith({
      where: { id: { in: ['a', 'b', 'd'] }, role: 'STUDENT' },
      data: { careerId: 'isc', facultyId: 'fing' },
    });
    updateMany.mockResolvedValueOnce({ count: 0 });
    await expect(service.assignCareer({ userIds: ['d'], careerId: null })).rejects.toThrow(/alumnos/);
  });

  it('rechaza crear demasiadas cuentas en una sola petición', async () => {
    findMany.mockResolvedValue([]);
    const rows = Array.from({ length: 101 }, (_, i) => row(i + 2, String(500000000 + i)));
    await expect(service.importStudents({ rows })).rejects.toBeInstanceOf(BadRequestException);
  });
});

describe('UsersService.importTeachers', () => {
  const findMany = jest.fn();
  const createMany = jest.fn();
  const service = new UsersService({
    user: { findMany, createMany },
  } as unknown as PrismaService, { forget: jest.fn() } as unknown as SessionStateService);

  beforeEach(() => {
    findMany.mockReset().mockResolvedValue([{ username: 'D1002' }]);
    createMany.mockReset().mockResolvedValue({ count: 1 });
  });

  it('la vista previa marca los que ya tienen cuenta y no crea nada', async () => {
    const result = await service.importTeachers({ rows: [teacher(2, 'D1001'), teacher(3, 'd1002')], dryRun: true });
    expect(result.summary).toEqual({ new: 1, created: 0, exists: 1, errors: 0 });
    expect(createMany).not.toHaveBeenCalled();
  });

  it('crea docentes sin carrera, con cambio de contraseña obligatorio', async () => {
    const result = await service.importTeachers({ rows: [teacher(2, 'D1001'), teacher(3, 'D1002')] });
    expect(result.summary).toEqual({ new: 0, created: 1, exists: 1, errors: 0 });
    // DEMOSTRACIÓN (temporal): la contraseña inicial es el número de empleado.
    expect(result.rows[0].initialPassword).toBe('D1001');
    expect(createMany).toHaveBeenCalledWith({
      data: [
        {
          username: 'D1001',
          fullName: 'Laura Ríos',
          role: 'TEACHER',
          passwordHash: 'hash:D1001',
          mustChangePassword: true,
          careerId: null,
          facultyId: null,
        },
      ],
      skipDuplicates: true,
    });
  });
});
