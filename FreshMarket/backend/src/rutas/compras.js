// Ordenes de compra: las carga el ETL; aqui se consultan (ORM) y se reciben (procedimiento).
const router = require('express').Router();
const { prisma, llamar } = require('../db');
const { id } = require('../validar');

// GET /api/compras?estado=pendiente
router.get('/', async (req, res) => {
  const ordenes = await prisma.ordenCompra.findMany({
    where: req.query.estado ? { estado: req.query.estado } : {},
    include: {
      proveedor: { select: { nombre: true } },
      detalles: { include: { producto: { select: { nombre: true } } } },
    },
    orderBy: { id: 'desc' },
  });
  res.json(ordenes);
});

// POST /api/compras/3/recibir  -> procedimiento recibir_orden_compra (crea los lotes)
router.post('/:id/recibir', async (req, res) => {
  res.json(await llamar('CALL recibir_orden_compra(?)', [id(req.params.id)]));
});

module.exports = router;
