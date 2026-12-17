// API REST de FreshMarket. Punto de entrada.
const express = require('express');
const { Prisma } = require('@prisma/client');

const app = express();
app.use(express.json());

// Los DECIMAL y BIGINT de la base se envian como numeros normales en el JSON
app.set('json replacer', function (clave, valor) {
  const original = this[clave];
  if (typeof original === 'bigint' || Prisma.Decimal.isDecimal(original)) return Number(original);
  return valor;
});

app.use('/api/productos', require('./rutas/productos'));
app.use('/api/clientes', require('./rutas/clientes'));
app.use('/api/pedidos', require('./rutas/pedidos'));
app.use('/api/compras', require('./rutas/compras'));
app.use('/api', require('./rutas/consultas')); // catalogo e inventario (vistas)

// Ruta inexistente
app.use((req, res) => res.status(404).json({ error: `La ruta ${req.method} ${req.path} no existe` }));

// Manejo de errores: convierte cada error en un estado HTTP y un mensaje claro
const ESTADOS = { DATOS_INVALIDOS: 400, NO_ENCONTRADO: 404, STOCK_INSUFICIENTE: 409, CONFLICTO: 409 };
app.use((e, req, res, _next) => {
  const texto = e.sqlMessage || e.meta?.driverAdapterError?.cause?.originalMessage || e.message || '';
  const negocio = /(DATOS_INVALIDOS|NO_ENCONTRADO|STOCK_INSUFICIENTE|CONFLICTO): (.*)/.exec(texto);

  if (e.status) return res.status(e.status).json({ error: e.status === 400 && e.type ? 'El cuerpo no es un JSON valido' : e.message });
  if (negocio) return res.status(ESTADOS[negocio[1]]).json({ error: negocio[2] });             // SIGNAL de un procedimiento
  if (e.code === 'P2025') return res.status(404).json({ error: 'El registro no existe' });
  if (e.code === 'P2002') return res.status(409).json({ error: 'Ya existe un registro con ese valor unico' });
  if (e.code === 'P2003') {
    return req.method === 'DELETE'
      ? res.status(409).json({ error: 'No se puede eliminar: tiene registros relacionados' })
      : res.status(400).json({ error: 'Un id relacionado no existe' });
  }
  if (e instanceof Prisma.PrismaClientValidationError) return res.status(400).json({ error: 'Datos con formato invalido' });

  console.error(new Date().toISOString(), req.method, req.path, e);
  res.status(500).json({ error: 'Error interno del servidor' });
});

const puerto = Number(process.env.PORT || 3000);
app.listen(puerto, () => console.log(`API FreshMarket escuchando en el puerto ${puerto}`));
