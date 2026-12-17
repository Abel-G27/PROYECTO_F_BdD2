-- =====================================================================
-- Numeros que deben mostrar los tableros (Power BI o Tableau), sin filtros.
-- Ejecutar:
--   docker compose exec db mariadb -ufreshmarket -pfreshmarket freshmarket
--     -e "source /proyecto/visualizacion/verificar.sql"
-- =====================================================================
SET NAMES utf8mb4;
USE freshmarket;

-- DASHBOARD 1: VENTAS Y RENTABILIDAD (vista_ventas)
SELECT 'V1 Tarjetas' AS consulta,
  SUM(venta) AS ventas, SUM(costo) AS costo_total, SUM(ganancia) AS ganancia_total,
  ROUND(SUM(ganancia) / SUM(venta) * 100, 1) AS margen_pct,
  COUNT(DISTINCT pedido_id) AS pedidos, SUM(cantidad) AS unidades_vendidas,
  ROUND(SUM(venta) / COUNT(DISTINCT pedido_id), 2) AS ticket_promedio
FROM vista_ventas;

SELECT 'V2 Ventas por mes y canal' AS consulta, mes, canal, SUM(venta) AS ventas
FROM vista_ventas GROUP BY mes, canal ORDER BY mes, canal;

SELECT 'V3 Top 10 productos' AS consulta, producto, SUM(cantidad) AS unidades_vendidas
FROM vista_ventas GROUP BY producto ORDER BY unidades_vendidas DESC, producto LIMIT 10;

SELECT 'V4 Rentabilidad por categoria' AS consulta, categoria, SUM(ganancia) AS ganancia_total,
  ROUND(SUM(ganancia) / SUM(venta) * 100, 1) AS margen_pct
FROM vista_ventas GROUP BY categoria ORDER BY categoria;

-- DASHBOARD 2: INVENTARIO Y VENCIMIENTOS (vista_inventario y vista_vencimientos)
SELECT 'I1 Stock por categoria' AS consulta, categoria, SUM(stock_disponible) AS stock_disponible
FROM vista_inventario GROUP BY categoria ORDER BY categoria;

SELECT 'I2 Alertas de stock minimo' AS consulta, producto, stock_disponible, stock_minimo, alerta
FROM vista_inventario WHERE alerta <> 'ok' ORDER BY producto;

SELECT 'I3 Lotes por vencer' AS consulta, semaforo, COUNT(*) AS lotes, SUM(unidades) AS unidades
FROM vista_vencimientos WHERE semaforo <> 'vencido' GROUP BY semaforo ORDER BY semaforo;

SELECT 'I4 Perdida por mes' AS consulta, mes_vencimiento, SUM(costo) AS perdida
FROM vista_vencimientos WHERE semaforo = 'vencido' GROUP BY mes_vencimiento ORDER BY mes_vencimiento;

SELECT 'I5 Tasa de perdida' AS consulta, SUM(costo_perdido) AS perdida, SUM(costo_vendido) AS costo_vendido,
  ROUND(SUM(costo_perdido) / (SUM(costo_vendido) + SUM(costo_perdido)) * 100, 1) AS tasa_perdida_pct
FROM vista_inventario;
