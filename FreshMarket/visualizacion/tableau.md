# Tablero en Tableau Desktop (Mac o Windows)

Tableau se conecta **En vivo** (Live): no guarda una copia de los datos, consulta MariaDB cada vez que se actualiza. La otra opción es [Power BI](powerbi.md): las dos usan las mismas tres vistas y muestran los mismos números.

Antes: el proyecto levantado (`docker compose ps` muestra `db` en `healthy`).

## 1. Instalar
1. Tableau Desktop Free Edition: <https://www.tableau.com/products/desktop/download>. Regístrese y actívelo (es gratis). No puede publicar en la nube; para este proyecto no hace falta.
2. Driver ODBC de MySQL **versión 8.0** (no la 9): <https://downloads.mysql.com/archives/c-odbc/>. Tableau usa su conector MySQL, que funciona con MariaDB. La versión 9 no trae el método de autenticación que usa MariaDB.
   - **Mac:** primero instale **iODBC Driver Manager** desde <https://www.iodbc.org/>. Luego, en la página del driver elija la 8.0 más reciente, macOS, y el paquete **ARM 64-bit** si su Mac tiene chip Apple (M1, M2, M3...) o **x86 64-bit** si es Intel (lo ve en **Apple > Acerca de esta Mac**).
   - **Windows:** la 8.0 más reciente para Windows, 64 bits (`.msi`).
3. Reinicie Tableau.

## 2. Conectar
1. **Conectar > A un servidor > MySQL** (si no aparece, **Más...**).
2. Servidor `127.0.0.1`, puerto `33917`, base de datos `freshmarket`, usuario `freshmarket`, contraseña `freshmarket`, sin SSL. **Iniciar sesión**.
3. Arriba a la derecha, **Conexión: En vivo** (no Extracción).
4. Arrastre `vista_ventas` al lienzo. Cambie el nombre de la fuente (doble clic arriba del lienzo) a `FM Ventas`.
5. Cree dos fuentes más con las otras vistas: menú **Datos > Nueva fuente de datos**, mismos datos de conexión. `FM Inventario` con `vista_inventario` y `FM Vencimientos` con `vista_vencimientos`. Las tres **En vivo**.

## 3. Campos calculados
Seleccione la fuente en el panel **Datos** y use **Análisis > Crear campo calculado**. Son los mismos nombres que las medidas de Power BI.

| Fuente | Nombre | Fórmula |
|---|---|---|
| FM Ventas | Ventas | `SUM([venta])` |
| FM Ventas | Costo total | `SUM([costo])` |
| FM Ventas | Ganancia total | `SUM([ganancia])` |
| FM Ventas | Margen % | `SUM([ganancia]) / SUM([venta])` |
| FM Ventas | Pedidos | `COUNTD([pedido_id])` |
| FM Ventas | Unidades vendidas | `SUM([cantidad])` |
| FM Ventas | Ticket promedio | `SUM([venta]) / COUNTD([pedido_id])` |
| FM Inventario | Stock disponible | `SUM([stock_disponible])` |
| FM Inventario | Productos con alerta | `SUM(IIF([alerta] <> "ok", 1, 0))` |
| FM Inventario | Tasa de pérdida % | `SUM([costo_perdido]) / (SUM([costo_vendido]) + SUM([costo_perdido]))` |
| FM Vencimientos | Pérdida por vencimiento | `SUM(IIF([semaforo] = "vencido", [costo], 0))` |

Formato: clic derecho en el campo > **Propiedades predeterminadas > Formato de número**: moneda para los montos, porcentaje para Margen % y Tasa de pérdida %.

## 4. Dashboard 1: Ventas y rentabilidad (fuente FM Ventas)
Cree una hoja por visual (**Hoja de trabajo > Nueva hoja de trabajo**) y al final **Dashboard > Nuevo dashboard** para juntarlas.

| Visual | Cómo armarlo |
|---|---|
| Tarjetas | Arrastre **Nombres de medidas** a Filas y **Valores de medidas** a Texto. Deje solo Ventas, Ganancia total, Margen %, Pedidos y Ticket promedio |
| Ventas por día, semana y mes | Columnas: `fecha` (clic derecho > **Día** continuo). Filas: `Ventas`. Marca: Línea. Con el signo **+** / **-** de la píldora `fecha` se cambia entre año, mes, semana y día |
| Top 10 productos | Filas: `producto`. Columnas: `Unidades vendidas`. Arrastre `producto` a Filtros > pestaña **Superior** > **Por campo**: Superior 10 por `Unidades vendidas`. Ordene de mayor a menor |
| Rentabilidad por categoría | Columnas: `categoria`. Filas: `Ganancia total` y `Margen %`. Clic derecho en `Margen %` > **Eje doble**. Marcas: barras para Ganancia total y línea para Margen % |
| App vs tienda física | Columnas: `mes` (clic derecho > **Mes** discreto) y `canal`. Filas: `Ventas`. Color: `canal` |
| Filtros | Arrastre `mes`, `categoria` y `canal` a Filtros, clic derecho > **Mostrar filtro**, y en cada filtro **Aplicar a hojas de trabajo > Todas las que usan esta fuente de datos**. En la hoja del Top 10, clic derecho en cada filtro > **Agregar a contexto** |

## 5. Dashboard 2: Inventario y vencimientos
| Visual | Fuente | Cómo armarlo |
|---|---|---|
| Tarjetas Stock disponible, Productos con alerta, Tasa de pérdida % | FM Inventario | Como las tarjetas del dashboard 1 |
| Stock por categoría | FM Inventario | Filas: `categoria`. Columnas: `Stock disponible`. Barras ordenadas |
| Alertas de stock mínimo | FM Inventario | Filas (discretas): `producto`, `stock_disponible`, `stock_minimo`, `alerta` (en los números: clic derecho > **Dimensión**). Filtro: `alerta` excluir `ok` |
| Productos próximos a vencer | FM Vencimientos | Filas (discretas): `producto`, `fecha_vencimiento` (**Día exacto**), `dias_para_vencer` (**Dimensión**), `unidades` (**Dimensión**). Color: `semaforo` (**Editar colores**: rojo `#D64550`, amarillo `#E8B92E`, verde `#3B8F5A`). Marca: Cuadrado. Filtro: `semaforo` excluir `vencido` |
| Rotación de inventario | FM Inventario | Filas: `producto`. Columnas: `rotacion_30d`. Ordene de mayor a menor. Título: «Rotación: vendido en 30 días entre stock actual» |
| Pérdida por vencimiento por mes | FM Vencimientos | Columnas: `mes_vencimiento` (**Mes** discreto). Filas: `Pérdida por vencimiento`. Barras |

## 6. Demostración de tiempo real para el profesor
Tableau Desktop no se actualiza solo cada cierto tiempo: con la conexión **En vivo**, cada actualización consulta la base en ese momento.
1. Muestre la pestaña **Fuente de datos**: **Conexión: En vivo**.
2. Lea en voz alta las tarjetas **Pedidos** y **Ventas**.
3. En Postman ejecute **4. Pedidos > Crear venta en tienda sin cliente**. La respuesta trae el `total`.
4. En Tableau pulse **Comando + R** (Mac) o **F5** (Windows).
5. **Pedidos** sube en 1 y **Ventas** sube por ese total. En el dashboard 2 (actualice también), el stock de «Despensa y bebidas» bajó en 1.

## 7. Comprobar los números
```
docker compose exec db mariadb -ufreshmarket -pfreshmarket freshmarket -e "source /proyecto/visualizacion/verificar.sql"
```
Sin filtros, cada visual debe coincidir con su consulta (V1 a V4 dashboard 1, I1 a I5 dashboard 2).

Guarde el libro como `visualizacion/tablero_freshmarket.twb`. El archivo no guarda la contraseña: al abrirlo la pide (`freshmarket`).

## Problemas comunes
| Problema | Solución |
|---|---|
| `Authentication plugin 'mysql_native_password' cannot be loaded` | Tiene el driver 9. Instale el 8.0 y reinicie Tableau |
| Tableau dice que falta el driver | Instale el driver del paso 1 (en Mac, primero iODBC) y reinicie Tableau |
| `Can't connect to MySQL server` | El proyecto no está levantado: `docker compose ps` |
| Un número no coincide con `verificar.sql` | Quite los filtros, confirme **En vivo** y actualice |
| Un campo calculado aparece en rojo | Borre el nombre del campo, escriba `[` y elíjalo de la lista |

**Si el driver ODBC no funciona en su Mac:** descargue **MariaDB Connector/J** (`.jar`) de <https://mariadb.com/downloads/connectors/>, cópielo en `~/Library/Tableau/Drivers` y reinicie Tableau. Conecte con **Más... > Otras bases de datos (JDBC)**, URL `jdbc:mariadb://127.0.0.1:33917/freshmarket`, dialecto **MySQL**, mismo usuario y contraseña.
