// Validaciones sencillas que comparten las rutas.

// Error con estado HTTP: el manejador de errores de app.js lo responde tal cual
function errorHttp(status, mensaje) {
  return Object.assign(new Error(mensaje), { status });
}

// Convierte el :id de la ruta en numero entero positivo
function id(texto) {
  const n = Number(texto);
  if (!Number.isInteger(n) || n < 1) throw errorHttp(400, 'El id debe ser un numero entero positivo');
  return n;
}

// Exige que el cuerpo traiga los campos indicados
function requeridos(cuerpo, campos) {
  const faltan = campos.filter((c) => cuerpo?.[c] === undefined || cuerpo[c] === null || cuerpo[c] === '');
  if (faltan.length) throw errorHttp(400, `Faltan campos obligatorios: ${faltan.join(', ')}`);
}

// Copia solo los campos permitidos (evita que se escriban columnas no previstas)
function tomar(cuerpo, campos) {
  return Object.fromEntries(campos.filter((c) => cuerpo?.[c] !== undefined).map((c) => [c, cuerpo[c]]));
}

module.exports = { errorHttp, id, requeridos, tomar };
