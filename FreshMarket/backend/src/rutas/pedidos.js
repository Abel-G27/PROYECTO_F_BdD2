// Pedidos: se crean con el procedimiento procesar_pedido (FEFO) y se consultan con el ORM.
const router = require('express').Router();
const { prisma, llamar } = require('../db');
const { errorHttp, id, requeridos } = require('../validar');

const CANALES = ['app', 'tienda'];
const PAGOS = ['efectivo', 'tarjeta', 'yappy'];
const ESTADOS = ['pendiente', 'preparando', 'enviado', 'entregado'];

const DETALLE = {
  cliente: { select: { id: true, nombre: true } },
  detalles: { include: { producto: { select: { nombre: true } } }, orderBy: { id: 'asc' } },
};

// El total no se guarda: es la suma de los subtotales
function conTotal(pedido) {
  const total = pedido.detalles.reduce((suma, d) => suma + Number(d.subtotal), 0);
  return { ...pedido, total: Math.round(total * 100) / 100 };
}

// POST /api/pedidos
// { "canal": "app", "cliente_id": 1, "direccion_entrega": "Calle 50", "metodo_pago": "tarjeta",
//   "productos": [ { "producto_id": 4, "cantidad": 2 } ] }
router.post('/', async (req, res) => {
  const b = req.body;
  requeridos(b, ['canal', 'metodo_pago', 'productos']);
  if (!CANALES.includes(b.canal)) throw errorHttp(400, `canal debe ser: ${CANALES.join(', ')}`);
  if (!PAGOS.includes(b.metodo_pago)) throw errorHttp(400, `metodo_pago debe ser: ${PAGOS.join(', ')}`);
  const entero = (n) => Number.isInteger(n) && n > 0;
  if (!Array.isArray(b.productos) || !b.productos.length
      || !b.productos.every((p) => entero(p?.producto_id) && entero(p?.cantidad))) {
    throw errorHttp(400, 'productos debe ser una lista de { producto_id, cantidad } con enteros positivos');
  }

  const r = await llamar('CALL procesar_pedido(?, ?, ?, ?, ?)',
    [b.canal, b.cliente_id ?? null, b.direccion_entrega ?? null, b.metodo_pago, JSON.stringify(b.productos)]);
  const pedido = await prisma.pedido.findUnique({ where: { id: r.pedido_id }, include: DETALLE });
  res.status(201).json(conTotal(pedido));
});

// GET /api/pedidos?canal=app&estado=pendiente
router.get('/', async (req, res) => {
  const filtro = {};
  if (req.query.canal) filtro.canal = req.query.canal;
  if (req.query.estado) filtro.estado = req.query.estado;
  const pedidos = await prisma.pedido.findMany({ where: filtro, include: DETALLE, orderBy: { id: 'desc' } });
  res.json(pedidos.map(conTotal));
});

router.get('/:id', async (req, res) => {
  const pedido = await prisma.pedido.findUnique({ where: { id: id(req.params.id) }, include: DETALLE });
  if (!pedido) throw errorHttp(404, 'El pedido no existe');
  res.json(conTotal(pedido));
});

// PATCH /api/pedidos/5/estado   { "estado": "enviado" }
router.patch('/:id/estado', async (req, res) => {
  requeridos(req.body, ['estado']);
  if (!ESTADOS.includes(req.body.estado)) throw errorHttp(400, `estado debe ser: ${ESTADOS.join(', ')}`);
  const pedido = await prisma.pedido.update({
    where: { id: id(req.params.id) }, data: { estado: req.body.estado }, include: DETALLE,
  });
  res.json(conTotal(pedido));
});

module.exports = router;
