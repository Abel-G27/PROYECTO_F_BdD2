# FreshMarket: sistema omnicanal para supermercado

Proyecto final de Base de Datos II. Una base de datos MariaDB central para la tienda física y la app de delivery: controla lotes y vencimientos, descuenta el stock con FEFO (sale primero lo que vence primero) y alimenta un tablero en tiempo real.

| Parte | Tecnología | Carpeta |
|---|---|---|
| Base de datos: 10 tablas (3FN), 4 vistas, 3 procedimientos | MariaDB 11.4 | `database/` |
| API REST: 20 endpoints, CRUD con ORM y consultas crudas | Node.js 22, Express, Prisma | `backend/` |
| ETL automatizado (todos los días a las 02:00) | Python 3.12, pandas | `etl/` |
| Pruebas funcionales y de carga | Postman, JMeter 5.6.3 | `tests/` |
| Tablero en tiempo real | Power BI **o** Tableau | `visualizacion/` |
| Caso de uso y diagrama entidad-relación | | `docs/` |

## Qué necesita
- **Docker Desktop** (Mac o Windows), abierto. Es lo único necesario para levantar el proyecto.
- Para las pruebas: **Postman** y **JMeter 5.6.3** (necesita Java 17 o superior).
- Para el tablero: **Power BI Desktop** (Windows) o **Tableau Desktop** (Mac o Windows). Cada integrante usa uno.

Los comandos de esta guía son iguales en la Terminal de Mac y en PowerShell de Windows. Se escriben dentro de la carpeta del proyecto.

## 1. Levantar el proyecto
1. Abra Docker Desktop y espere a que diga que está funcionando.
2. Abra una terminal en la carpeta del proyecto (en VS Code: **Terminal > New Terminal**).
3. Construya e inicie todo (la primera vez tarda unos minutos):
   ```
   docker compose up -d --build
   ```
4. Revise el estado:
   ```
   docker compose ps
   ```
   Debe ver tres servicios: `db` con `(healthy)`, `api` y `etl` con `Up`.
5. Abra en el navegador <http://localhost:38471/api/catalogo>: aparece la lista de productos en JSON.

La base se crea sola la primera vez con los scripts de `database/` (tablas, vistas, procedimientos y datos de prueba).

## 2. Probar cada parte
Hágalo en este orden, sin recrear la base entre un paso y otro.

### 2.1 Base de datos
```
docker compose exec db mariadb -ufreshmarket -pfreshmarket freshmarket -e "source /proyecto/tests/base_datos/pruebas.sql"
```
Al final: 22 filas con `OK` y `pruebas_ok 22 | fallas 0`. Prueba precios, FEFO, alertas, errores y recepción de compras. No cambia los datos de ejemplo.

### 2.2 ETL
```
docker compose exec etl python etl.py
```
Debe decir `TRANSFORM 6 validas, 5 rechazadas` (las 5 tienen errores a propósito) y `ordenes nuevas 3`. Si lo ejecuta otra vez, dice `ordenes ya cargadas 3`: no duplica. El log queda en `etl/logs/`. Detalles en [`etl/README.md`](etl/README.md).

### 2.3 API con Postman
1. En Postman: **Import** y elija los dos archivos de `tests/postman/`.
2. Arriba a la derecha seleccione el entorno **FreshMarket**.
3. Clic en la colección **FreshMarket API > Run** (Runner) > **Run FreshMarket API**.
4. Resultado esperado: 55 peticiones, ninguna fallida. Para el reporte: **Export Results** en el Runner y captura de pantalla.

La colección se puede repetir las veces que quiera. Ejecute antes el ETL (2.2) para que la prueba «Recibir orden» use una orden real.

### 2.4 Carga y estrés con JMeter
Cada comando en una línea. En Windows use `jmeter.bat` en lugar de `jmeter` (o la ruta completa, por ejemplo `C:\jmeter\apache-jmeter-5.6.3\bin\jmeter.bat`).
1. Preparar 10 productos de prueba con mucho stock:
   ```
   docker compose exec db mariadb -ufreshmarket -pfreshmarket freshmarket -e "source /proyecto/tests/jmeter/preparar_carga.sql"
   ```
2. Carga: 100 usuarios, 10 vueltas, 1 segundo de pausa entre peticiones (unos 45 segundos). Genera el reporte HTML:
   ```
   jmeter -n -t tests/jmeter/plan_carga.jmx -l tests/jmeter/reportes/carga.jtl -e -o tests/jmeter/reportes/carga
   ```
3. Estrés: los mismos 100 usuarios sin pausa:
   ```
   jmeter -n -t tests/jmeter/plan_carga.jmx -Jpausa=0 -l tests/jmeter/reportes/estres.jtl -e -o tests/jmeter/reportes/estres
   ```
4. Comprobar que no se perdió ni se descontó de más ninguna unidad:
   ```
   docker compose exec db mariadb -ufreshmarket -pfreshmarket freshmarket -e "source /proyecto/tests/jmeter/verificar_carga.sql"
   ```
   `unidades_vendidas` debe ser igual a `unidades_descontadas` (con las dos pruebas: 2000 pedidos y 4000 unidades).
5. Borrar los datos de la prueba (para que no aparezcan en el tablero):
   ```
   docker compose exec db mariadb -ufreshmarket -pfreshmarket freshmarket -e "source /proyecto/tests/jmeter/limpiar_carga.sql"
   ```

Los reportes quedan en `tests/jmeter/reportes/carga/index.html` y `estres/index.html`. Para repetir, borre antes esas carpetas: JMeter no escribe sobre un reporte existente. Se puede cambiar la cantidad de usuarios con `-Jusuarios=50` y las vueltas con `-Jvueltas=20`.

### 2.5 Tablero en tiempo real
Elija uno: [Power BI](visualizacion/powerbi.md) (Windows) o [Tableau](visualizacion/tableau.md) (Mac o Windows). Los dos usan las mismas vistas y muestran los mismos números. Cada guía explica cómo demostrar el tiempo real al profesor. Para comprobar los números:
```
docker compose exec db mariadb -ufreshmarket -pfreshmarket freshmarket -e "source /proyecto/visualizacion/verificar.sql"
```

## 3. Accesos (solo para desarrollo)
| Qué | Dónde | Usuario / clave |
|---|---|---|
| API | `http://localhost:38471/api` | sin usuario |
| Base de datos (Power BI, Tableau, DBeaver...) | `127.0.0.1`, puerto `33917`, base `freshmarket` | `freshmarket` / `freshmarket` |
| Administrador de la base | mismo servidor | `root` / `root` |

Dentro de Docker los puertos son los normales (3000 la API y 3306 la base); en su computadora son 38471 y 33917.

## 4. Endpoints
| Método | Ruta | Qué hace | Cómo |
|---|---|---|---|
| GET | `/api/catalogo?categoria=&buscar=` | Catálogo con stock y precio final | Consulta cruda a `vista_catalogo_app` |
| GET | `/api/inventario?alerta=` | Stock, alerta y rotación por producto | Consulta cruda a `vista_inventario` |
| GET | `/api/inventario/vencimientos?semaforo=` | Lotes por vencer y vencidos | Consulta cruda a `vista_vencimientos` |
| GET | `/api/productos?categoria_id=` | Listar productos | ORM |
| GET | `/api/productos/{id}` | Ver un producto | ORM |
| POST | `/api/productos` | Crear producto | ORM |
| PUT | `/api/productos/{id}` | Actualizar producto | ORM |
| DELETE | `/api/productos/{id}` | Eliminar producto (409 si tiene lotes o ventas) | ORM |
| GET | `/api/productos/{id}/precio?cantidad=` | Precio con promoción | Procedimiento `calcular_precio_con_promo` |
| GET | `/api/clientes` | Listar clientes | ORM |
| GET | `/api/clientes/{id}` | Ver un cliente | ORM |
| POST | `/api/clientes` | Crear cliente | ORM |
| PUT | `/api/clientes/{id}` | Actualizar cliente | ORM |
| DELETE | `/api/clientes/{id}` | Eliminar cliente (409 si tiene pedidos) | ORM |
| POST | `/api/pedidos` | Crear pedido con FEFO | Procedimiento `procesar_pedido` |
| GET | `/api/pedidos?canal=&estado=` | Listar pedidos con su total | ORM |
| GET | `/api/pedidos/{id}` | Ver un pedido | ORM |
| PATCH | `/api/pedidos/{id}/estado` | Cambiar estado | ORM |
| GET | `/api/compras?estado=` | Órdenes de compra cargadas por el ETL | ORM |
| POST | `/api/compras/{id}/recibir` | Recibir la orden y crear los lotes | Procedimiento `recibir_orden_compra` |

Ejemplo de pedido:
```json
{ "canal": "app", "cliente_id": 1, "direccion_entrega": "Calle 50", "metodo_pago": "tarjeta",
  "productos": [ { "producto_id": 4, "cantidad": 2 } ] }
```
`canal`: `app` (necesita `cliente_id` y `direccion_entrega`) o `tienda`. `metodo_pago`: `efectivo`, `tarjeta` o `yappy`.

Códigos de respuesta: 200 correcto, 201 creado, 204 eliminado, 400 datos inválidos, 404 no existe, 409 conflicto (sin stock, dato repetido o registro en uso), 500 error interno. Los errores responden `{ "error": "mensaje" }`.

## 5. Estructura
```
database/          01_tablas.sql, 02_vistas.sql, 03_procedimientos.sql, 04_datos.sql
backend/           API: src/app.js, src/db.js, src/validar.js, src/rutas/, prisma/schema.prisma
etl/               etl.py, datos/compras_proveedores.csv, logs/
tests/base_datos/  pruebas.sql
tests/postman/     colección y entorno
tests/jmeter/      plan_carga.jmx, scripts SQL de preparación, verificación y limpieza, reportes/
visualizacion/     powerbi.md, tableau.md, verificar.sql
docs/              caso_uso.md, diagrama_er.png
```

## 6. Datos de prueba
Simulados y pequeños, para revisarlos a mano en `database/04_datos.sql`: 5 categorías, 12 productos, 3 promociones, 57 lotes, 5 clientes, 3 proveedores y 38 pedidos de los últimos 60 días. Las fechas son relativas al día en que se crea la base, así que siempre hay lotes por vencer, lotes vencidos y alertas.

## 7. Detener y volver a empezar
| Para | Comando |
|---|---|
| Detener (los datos se conservan) | `docker compose down` |
| Volver a iniciar | `docker compose up -d` |
| Borrar la base y crearla de nuevo con los datos de ejemplo | `docker compose down -v` y luego `docker compose up -d --build` |
| Ver los mensajes de un servicio | `docker compose logs api` (o `db`, `etl`) |

Recree la base antes de presentar: así las fechas de los datos quedan al día.

## 8. Problemas comunes
| Problema | Solución |
|---|---|
| `Cannot connect to the Docker daemon` | Docker Desktop no está abierto |
| `port is already allocated` | Otro programa usa el puerto 33917 o 38471. Ciérrelo, o cambie el número de la izquierda en `ports` de `docker-compose.yml` (y en Postman, JMeter y el tablero) |
| La API no responde justo después de iniciar | Espere a que `db` diga `healthy` y revise `docker compose logs api` |
| Cambió un archivo de `database/` y no se nota | Los scripts solo se ejecutan con la base vacía: `docker compose down -v` y `docker compose up -d --build` |
| JMeter: `Cannot write to ... reportes/carga` | Borre la carpeta del reporte anterior |
