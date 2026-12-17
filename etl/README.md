# ETL de compras a proveedores

Los proveedores envían sus órdenes en archivos CSV. El ETL las lee, las limpia y las guarda en MariaDB. Todo está en un solo archivo: [`etl.py`](etl.py).

```
datos/*.csv  -->  EXTRACT  -->  TRANSFORM  -->  LOAD  -->  MariaDB
                 (pandas)     (limpiar y      (una sola
                               validar)        transaccion)
```

## 1. Extract
Lee todos los `.csv` de `etl/datos/`. Todo se lee como texto, para poder validar cada valor después.

Columnas del archivo: `rut_proveedor, proveedor, numero_orden, fecha_orden, codigo_barra, producto, categoria, unidad, vida_util_dias, costo_unitario, cantidad`.

## 2. Transform
Por cada fila:

| Paso | Ejemplo |
|---|---|
| Quita espacios de sobra | `"  Yogurt   natural "` pasa a `"Yogurt natural"` |
| Acepta costos con `$` o coma decimal | `$0.58` y `0,60` pasan a `0.58` y `0.60` |
| Acepta dos formatos de fecha | `2026-12-14` y `14/12/2026` |
| La categoría puede venir en mayúsculas o minúsculas | `lácteos` es `Lácteos` |
| Calcula el precio de venta | costo + 45 %, redondeado hacia arriba a 5 centavos: costo 1.10 da 1.60 |

Una fila se **rechaza** (y se anota el motivo en el log) si: el código de barras está vacío o tiene letras, la categoría no existe, el costo no es un número mayor que cero, la cantidad no es un entero mayor que cero o la fecha no es válida (por ejemplo 31/02/2026).

El archivo de ejemplo `compras_proveedores.csv` tiene 11 filas: **6 válidas y 5 rechazadas a propósito**, una por cada regla.

## 3. Load
En **una sola transacción** (si algo falla, se deshace todo):
1. Proveedor: si el RUC no existe, lo crea.
2. Producto: si el código de barras no existe, lo crea; si existe y el precio calculado cambió, actualiza `precio_publico`.
3. Orden de compra: crea una por cada `numero_orden` del proveedor, con estado `pendiente`, y su detalle. Si esa orden ya se había cargado, la salta: el ETL se puede ejecutar varias veces sin duplicar nada.

Las órdenes quedan **pendientes**. Cuando la mercadería llega, se recibe con la API (`POST /api/compras/{id}/recibir`), que llama al procedimiento `recibir_orden_compra` y crea los lotes con su fecha de vencimiento.

## Automatización
El contenedor `etl` queda encendido y ejecuta el proceso **todos los días a las 02:00** (hora de Panamá). La hora se cambia con `ETL_HORA` en `docker-compose.yml`.

Ejecución manual:
```
docker compose exec etl python etl.py
```

Cada ejecución escribe en pantalla y en `etl/logs/etl_AAAA-MM-DD.log`:
```
INFO === Inicio del ETL ===
INFO EXTRACT   11 filas leidas de la carpeta datos/
INFO TRANSFORM 6 validas, 5 rechazadas
WARNING RECHAZADA compras_proveedores.csv fila 8: costo_unitario no es un numero: 'gratis'
...
INFO LOAD      ordenes nuevas       3
INFO === ETL terminado en 0.1 s ===
```
La segunda vez dice `ordenes nuevas 0` y `ordenes ya cargadas 3`.

Para probar con datos nuevos, agregue un CSV con las mismas columnas en `etl/datos/` y vuelva a ejecutar.
