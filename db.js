// Conexion a MariaDB.
//  - prisma: el ORM. Se usa para el CRUD y para consultas crudas a las vistas ($queryRaw).
//  - pool: conector directo de MariaDB, solo para llamar procedimientos (CALL),
//    porque el adaptador de Prisma no lee los resultados que devuelve un CALL.
const { PrismaClient } = require('@prisma/client');
const { PrismaMariaDb } = require('@prisma/adapter-mariadb');
const mariadb = require('mariadb');

const config = {
  host: process.env.DB_HOST || 'localhost',
  port: Number(process.env.DB_PORT || 33917),
  user: process.env.DB_USER || 'freshmarket',
  password: process.env.DB_PASSWORD || 'freshmarket',
  database: process.env.DB_NAME || 'freshmarket',
  connectionLimit: 20,
};

const prisma = new PrismaClient({ adapter: new PrismaMariaDb(config) });
const pool = mariadb.createPool({ ...config, bigIntAsNumber: true, decimalAsNumber: true, insertIdAsNumber: true });

// Llama un procedimiento y devuelve la primera fila que responde.
// Si dos pedidos chocan (interbloqueo), la base deshace uno; se reintenta hasta 3 veces.
async function llamar(sql, parametros) {
  for (let intento = 1; ; intento++) {
    try {
      const resultado = await pool.query(sql, parametros);
      return resultado[0][0];
    } catch (e) {
      const choque = e.errno === 1213 || e.errno === 1205;
      if (!choque || intento === 3) throw e;
      await new Promise((r) => setTimeout(r, 50 * intento));
    }
  }
}

module.exports = { prisma, pool, llamar };
