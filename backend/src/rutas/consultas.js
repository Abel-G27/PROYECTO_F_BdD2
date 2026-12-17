// Consultas crudas (SQL escrito a mano) sobre las vistas de la base de datos.
// Los valores van como parametros (${...}): Prisma los envia aparte, nunca pegados al SQL.
const router = require('express').Router();
const { prisma } = require('../db');

// GET /api/catalogo?categoria=Carnes&buscar=pollo
router.get('/catalogo', async (req, res) => {
  const categoria = req.query.categoria || null;
  const buscar = req.query.buscar || null;
  const productos = await prisma.$queryRaw`
    SELECT * FROM vista_catalogo_app
    WHERE (${categoria} IS NULL OR categoria = ${categoria})
      AND (${buscar} IS NULL OR nombre LIKE CONCAT('%', ${buscar}, '%'))
    ORDER BY categoria, nombre`;
  res.json(productos);
});

// GET /api/inventario?alerta=bajo   (alerta: agotado, bajo u ok)
router.get('/inventario', async (req, res) => {
  const alerta = req.query.alerta || null;
  res.json(await prisma.$queryRaw`
    SELECT * FROM vista_inventario
    WHERE ${alerta} IS NULL OR alerta = ${alerta}
    ORDER BY categoria, producto`);
});

// GET /api/inventario/vencimientos?semaforo=rojo   (vencido, rojo, amarillo, verde)
router.get('/inventario/vencimientos', async (req, res) => {
  const semaforo = req.query.semaforo || null;
  res.json(await prisma.$queryRaw`
    SELECT * FROM vista_vencimientos
    WHERE ${semaforo} IS NULL OR semaforo = ${semaforo}
    ORDER BY fecha_vencimiento, lote_id`);
});

module.exports = router;
