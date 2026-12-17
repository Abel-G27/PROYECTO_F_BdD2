// CRUD de productos con el ORM, y precio con promocion (procedimiento almacenado).
const router = require('express').Router();
const { prisma, pool } = require('../db');
const { errorHttp, id, requeridos, tomar } = require('../validar');

const CAMPOS = ['codigo_barra', 'nombre', 'descripcion', 'precio_publico', 'unidad_medida',
  'stock_minimo', 'vida_util_dias', 'estado', 'categoria_id'];

function revisarPrecio(datos) {
  if (datos.precio_publico !== undefined && !(Number(datos.precio_publico) > 0)) {
    throw errorHttp(400, 'precio_publico debe ser mayor que cero');
  }
}

// GET /api/productos?categoria_id=1
router.get('/', async (req, res) => {
  const filtro = req.query.categoria_id ? { categoria_id: id(req.query.categoria_id) } : {};
  const productos = await prisma.producto.findMany({
    where: filtro,
    include: { categoria: { select: { nombre: true } } },
    orderBy: { id: 'asc' },
  });
  res.json(productos);
});

// GET /api/productos/5
router.get('/:id', async (req, res) => {
  const producto = await prisma.producto.findUnique({
    where: { id: id(req.params.id) },
    include: { categoria: { select: { nombre: true } } },
  });
  if (!producto) throw errorHttp(404, 'El producto no existe');
  res.json(producto);
});

// POST /api/productos
router.post('/', async (req, res) => {
  requeridos(req.body, ['codigo_barra', 'nombre', 'precio_publico', 'categoria_id']);
  const datos = tomar(req.body, CAMPOS);
  revisarPrecio(datos);
  const producto = await prisma.producto.create({ data: datos });
  res.status(201).json(producto);
});

// PUT /api/productos/5  (actualiza los campos que se envien)
router.put('/:id', async (req, res) => {
  const datos = tomar(req.body, CAMPOS);
  if (!Object.keys(datos).length) throw errorHttp(400, 'No se envio ningun campo para actualizar');
  revisarPrecio(datos);
  const producto = await prisma.producto.update({ where: { id: id(req.params.id) }, data: datos });
  res.json(producto);
});

// DELETE /api/productos/5  (si ya tiene lotes o ventas, responde 409: se debe desactivar)
router.delete('/:id', async (req, res) => {
  await prisma.producto.delete({ where: { id: id(req.params.id) } });
  res.status(204).end();
});

// GET /api/productos/5/precio?cantidad=3  -> procedimiento calcular_precio_con_promo
router.get('/:id/precio', async (req, res) => {
  const cantidad = Number(req.query.cantidad || 1);
  if (!Number.isInteger(cantidad) || cantidad < 1) throw errorHttp(400, 'cantidad debe ser un entero mayor que cero');
  // Los parametros OUT (@u, @d, @t) se leen en la misma conexion
  const conexion = await pool.getConnection();
  try {
    await conexion.query('CALL calcular_precio_con_promo(?, ?, @u, @d, @t)', [id(req.params.id), cantidad]);
    const [r] = await conexion.query('SELECT @u AS precio_unitario, @d AS descuento, @t AS total');
    res.json({ producto_id: Number(req.params.id), cantidad, precio_unitario: Number(r.precio_unitario),
      descuento: Number(r.descuento), total: Number(r.total) });
  } finally {
    conexion.release();
  }
});

module.exports = router;
