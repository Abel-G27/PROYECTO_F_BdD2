// CRUD de clientes con el ORM.
const router = require('express').Router();
const { prisma } = require('../db');
const { errorHttp, id, requeridos, tomar } = require('../validar');

const CAMPOS = ['nombre', 'email', 'telefono'];

router.get('/', async (req, res) => {
  res.json(await prisma.cliente.findMany({ orderBy: { id: 'asc' } }));
});

router.get('/:id', async (req, res) => {
  const cliente = await prisma.cliente.findUnique({ where: { id: id(req.params.id) } });
  if (!cliente) throw errorHttp(404, 'El cliente no existe');
  res.json(cliente);
});

router.post('/', async (req, res) => {
  requeridos(req.body, ['nombre', 'email']);
  if (!/^\S+@\S+\.\S+$/.test(req.body.email)) throw errorHttp(400, 'email no es valido');
  res.status(201).json(await prisma.cliente.create({ data: tomar(req.body, CAMPOS) }));
});

router.put('/:id', async (req, res) => {
  const datos = tomar(req.body, CAMPOS);
  if (!Object.keys(datos).length) throw errorHttp(400, 'No se envio ningun campo para actualizar');
  res.json(await prisma.cliente.update({ where: { id: id(req.params.id) }, data: datos }));
});

// Si el cliente tiene pedidos responde 409: se conserva el historial de ventas
router.delete('/:id', async (req, res) => {
  await prisma.cliente.delete({ where: { id: id(req.params.id) } });
  res.status(204).end();
});

module.exports = router;
