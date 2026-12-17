# Caso de uso: gestión omnicanal del supermercado FreshMarket

## Problema
FreshMarket quiere vender por una app de delivery además de su tienda física, pero:
1. Los productos perecederos vencen en bodega sin venderse (pérdida de dinero).
2. Se acaba el stock de productos que se venden mucho (ventas perdidas).
3. La app no conoce el stock real de la tienda.

**Meta del negocio:** reducir 40 % la pérdida por vencimiento. Los datos del proyecto son simulados, así que el proyecto no demuestra esa reducción: entrega la forma de **medirla** (gráfico de pérdida por mes y tasa de pérdida).

## Solución: una base de datos central para los dos canales
```
 Proveedores (CSV) --> ETL nocturno --> MariaDB <-- API REST <-- App de delivery y caja (Postman)
                                          |
                                          +--> Power BI / Tableau (tiempo real)
```

## Recorrido completo (cómo se integra todo)
| Paso | Qué pasa | Componente |
|---|---|---|
| 1 | Un proveedor envía su orden en CSV. A las 02:00 el ETL la limpia, rechaza las filas con errores, actualiza precios y crea la orden de compra | ETL (`etl/etl.py`) |
| 2 | Llega la mercadería: `POST /api/compras/{id}/recibir`. Se crea un lote por producto con su fecha de vencimiento | API + procedimiento `recibir_orden_compra` |
| 3 | La app muestra el catálogo con stock real (sin contar lotes vencidos) y el precio con promoción | API + `vista_catalogo_app` |
| 4 | Un cliente compra por la app o en caja: `POST /api/pedidos`. Se descuenta el stock del lote que vence primero (FEFO), dentro de una transacción | API + procedimiento `procesar_pedido` |
| 5 | El gerente ve en el tablero las ventas, la ganancia, las alertas de stock mínimo y los lotes por vencer con semáforo, y se actualiza en tiempo real | Power BI o Tableau + vistas |
| 6 | Con el semáforo, el gerente pone en promoción lo que vence pronto. Con la alerta de stock mínimo, pide antes de quedarse sin producto | Decisión del negocio |
| 7 | Mes a mes compara la pérdida por vencimiento para saber si se acerca a la meta del 40 % | Tablero: «Pérdida por vencimiento por mes» y «Tasa de pérdida %» |

## Cómo se mide la meta
- **Pérdida por vencimiento:** costo de las unidades que quedaron en lotes ya vencidos (`vista_vencimientos`, semáforo `vencido`).
- **Tasa de pérdida %:** pérdida ÷ (costo de lo vendido + pérdida).
- **Meta:** que la pérdida de un mes sea como máximo el 60 % de la del mes de referencia (40 % menos).

## Qué prueba cada herramienta
| Herramienta | Qué demuestra |
|---|---|
| `tests/base_datos/pruebas.sql` | Precios, FEFO, alertas, errores y que nada queda a medias |
| Postman (55 peticiones) | Los 20 endpoints funcionan, con sus respuestas de error |
| JMeter | 100 usuarios a la vez; lo vendido coincide con lo descontado del stock |
| `visualizacion/verificar.sql` | Los números del tablero coinciden con la base |
