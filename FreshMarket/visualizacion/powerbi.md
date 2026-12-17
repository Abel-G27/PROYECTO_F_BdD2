# Tablero en Power BI Desktop (Windows)

Power BI se conecta en **DirectQuery**: no guarda una copia de los datos, consulta MariaDB cada vez. Por eso el tablero está en tiempo real. La otra opción es [Tableau](tableau.md): las dos usan las mismas tres vistas y muestran los mismos números.

Antes: el proyecto levantado (`docker compose ps` muestra `db` en `healthy`).

## 1. Instalar
1. Power BI Desktop: desde Microsoft Store o <https://www.microsoft.com/es-es/download/details.aspx?id=58494>.
2. Conector ODBC de MariaDB de **64 bits**, versión 3.1.10 o posterior: <https://mariadb.com/downloads/connectors/connectors-data-access/odbc-connector/>. Sin él, Power BI no muestra la opción MariaDB.
3. Reinicie Power BI.

## 2. Conectar
1. **Inicio > Obtener datos > Más...** Busque **MariaDB**, selecciónelo y pulse **Conectar**.
2. Servidor: `127.0.0.1:33917`. Base de datos: `freshmarket`.
3. Modo de conectividad: **DirectQuery** (no *Importar*). Aceptar.
4. En la ventana de credenciales, pestaña **Base de datos**: usuario `freshmarket`, contraseña `freshmarket`. Conectar.
5. Marque las tres vistas: `vista_ventas`, `vista_inventario` y `vista_vencimientos`. **Cargar**.
6. Abajo a la derecha debe decir **Modo de almacenamiento: DirectQuery**.

No hacen falta relaciones: cada visual usa una sola vista. Si en la vista **Modelo** Power BI creó alguna relación entre las vistas, bórrela (clic derecho > Eliminar), para que los números coincidan con `verificar.sql`.

## 3. Medidas
**Inicio > Nueva medida**, pegue cada línea y pulse Enter. Use los nombres tal cual: una medida no puede llamarse igual que una columna.

```dax
Ventas = SUM(vista_ventas[venta])
Costo total = SUM(vista_ventas[costo])
Ganancia total = SUM(vista_ventas[ganancia])
Margen % = DIVIDE([Ganancia total], [Ventas])
Pedidos = DISTINCTCOUNT(vista_ventas[pedido_id])
Unidades vendidas = SUM(vista_ventas[cantidad])
Ticket promedio = DIVIDE([Ventas], [Pedidos])
Stock disponible = SUM(vista_inventario[stock_disponible])
Productos con alerta = CALCULATE(COUNTROWS(vista_inventario), vista_inventario[alerta] <> "ok")
Tasa de pérdida % = DIVIDE(SUM(vista_inventario[costo_perdido]), SUM(vista_inventario[costo_vendido]) + SUM(vista_inventario[costo_perdido]))
Pérdida por vencimiento = CALCULATE(SUM(vista_vencimientos[costo]), vista_vencimientos[semaforo] = "vencido")
Color semáforo = SWITCH(SELECTEDVALUE(vista_vencimientos[semaforo]), "vencido", "#7F7F7F", "rojo", "#D64550", "amarillo", "#E8B92E", "verde", "#3B8F5A")
```

Formato (seleccione la medida, pestaña **Herramientas de medición**): moneda para Ventas, Costo total, Ganancia total, Ticket promedio y Pérdida por vencimiento; porcentaje para Margen % y Tasa de pérdida %.

## 4. Página 1: Ventas y rentabilidad (todo sale de `vista_ventas`)
| Visual | Tipo | Campos |
|---|---|---|
| Ventas, Ganancia total, Margen %, Pedidos, Ticket promedio | Tarjeta (una por medida) | La medida |
| Ventas por día, semana y mes | Gráfico de líneas | Eje X: `mes`, `semana` y `fecha`, en ese orden (permite bajar de nivel con las flechas del visual). Eje Y: `Ventas` |
| Top 10 productos | Barras horizontales | Eje Y: `producto`. Eje X: `Unidades vendidas`. En **Filtros de este objeto visual** > `producto` > tipo **N superior**, Mostrar 10, Por valor: `Unidades vendidas` > Aplicar |
| Rentabilidad por categoría | Gráfico de columnas y líneas | Eje X: `categoria`. Columnas: `Ganancia total`. Línea: `Margen %` |
| App vs tienda física | Columnas agrupadas | Eje X: `mes`. Leyenda: `canal`. Eje Y: `Ventas` |
| Filtros | Segmentación de datos (tres) | `mes`, `categoria`, `canal` |

## 5. Página 2: Inventario y vencimientos
| Visual | Tipo | Campos |
|---|---|---|
| Stock disponible, Productos con alerta, Tasa de pérdida % | Tarjetas | La medida |
| Stock por categoría | Barras | `vista_inventario[categoria]` y `Stock disponible` |
| Alertas de stock mínimo | Tabla | `producto`, `stock_disponible`, `stock_minimo`, `alerta` de `vista_inventario`. Filtro del visual: `alerta` no es `ok` |
| Productos próximos a vencer | Tabla | `producto`, `fecha_vencimiento`, `dias_para_vencer`, `unidades`, `semaforo` de `vista_vencimientos`. Filtro del visual: `semaforo` no es `vencido`. Color: en el panel **Formato > Elementos de celda**, elija la serie `semaforo` > **Color de fondo** activado > Estilo de formato **Valor de campo** > campo `Color semáforo` |
| Rotación de inventario | Barras horizontales | `vista_inventario[producto]` y `rotacion_30d` (resumen: Suma). Título: «Rotación: vendido en 30 días entre stock actual» |
| Pérdida por vencimiento por mes | Columnas | Eje X: `mes_vencimiento`. Eje Y: `Pérdida por vencimiento` |

## 6. Tiempo real: actualización automática
Haga clic en un espacio vacío de la página (sin ningún visual seleccionado). Panel **Formato de página > Actualización de página**: Activado, tipo **Intervalo fijo**, **10 segundos**. Repita en la página 2. Esta opción solo existe con DirectQuery.

## 7. Demostración para el profesor
1. Muestre **Modo de almacenamiento: DirectQuery** y la actualización cada 10 segundos.
2. Lea en voz alta las tarjetas **Pedidos** y **Ventas**.
3. En Postman ejecute **4. Pedidos > Crear venta en tienda sin cliente**. La respuesta trae el `total` de la venta.
4. Sin tocar Power BI, en menos de 10 segundos **Pedidos** sube en 1 y **Ventas** sube por ese total.
5. En la página 2, el stock de «Despensa y bebidas» bajó en 1 (se vendió un arroz).

## 8. Comprobar los números
```
docker compose exec db mariadb -ufreshmarket -pfreshmarket freshmarket -e "source /proyecto/visualizacion/verificar.sql"
```
Sin filtros aplicados, cada visual debe coincidir con su consulta (V1 a V4 para la página 1, I1 a I5 para la página 2).

Guarde el archivo como `visualizacion/tablero_freshmarket.pbix`.

## Problemas comunes
| Problema | Solución |
|---|---|
| No aparece MariaDB o pide un controlador | Instale el ODBC de MariaDB de 64 bits y reinicie Power BI |
| No conecta | Use `127.0.0.1:33917` (no `localhost`) y confirme que el proyecto está levantado |
| `Access denied` | **Archivo > Opciones y configuración > Configuración de origen de datos > Borrar permisos** y vuelva a escribir el usuario |
| No aparece «Actualización de página» | El modelo está en *Importar*. Vuelva a conectar en DirectQuery |
| «El nombre ya se usa» al crear una medida | Copie los nombres de la sección 3 tal cual |
