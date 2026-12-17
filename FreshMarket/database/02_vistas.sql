-- =====================================================================
-- 02 - VISTAS (4). Las usan la API y los tableros de Power BI / Tableau.
-- Regla de vencimiento: un lote se puede vender hasta el dia en que vence, inclusive.
-- =====================================================================
SET NAMES utf8mb4;
USE freshmarket;

-- 1. Catalogo de la app: productos activos con stock vendible y precio con promocion.
--    Es la UNICA regla de precios: el procedimiento calcular_precio_con_promo la lee de aqui.
CREATE OR REPLACE VIEW vista_catalogo_app AS
SELECT
  p.ID, p.codigo_barra, p.nombre, p.descripcion, p.unidad_medida,
  c.nombre AS categoria,
  CAST(COALESCE(s.stock, 0) AS INTEGER) AS stock_disponible,
  p.precio_publico,
  pr.tipo_descuento,
  pr.valor AS valor_descuento,
  CAST(CASE pr.tipo_descuento
         WHEN 'porcentaje' THEN ROUND(p.precio_publico * (1 - pr.valor / 100), 2)
         WHEN 'fijo'       THEN GREATEST(p.precio_publico - pr.valor, 0)
         ELSE p.precio_publico
       END AS DECIMAL(10,2)) AS precio_final
FROM Productos p
JOIN Categorias c ON c.ID = p.categoria_id
LEFT JOIN (SELECT producto_id, SUM(cantidad_actual) AS stock
           FROM Lotes
           WHERE fecha_vencimiento IS NULL OR fecha_vencimiento >= CURDATE()
           GROUP BY producto_id) s ON s.producto_id = p.ID
-- Si hubiera dos promociones vigentes se usa la mas reciente
LEFT JOIN Promociones pr ON pr.ID = (SELECT MAX(x.ID) FROM Promociones x
                                     WHERE x.producto_id = p.ID
                                       AND CURDATE() BETWEEN x.fecha_inicio AND x.fecha_fin)
WHERE p.estado = 'activo';

-- 2. Vencimientos: lotes con unidades que vencen en 30 dias o menos, y los ya vencidos.
--    Un lote vencido con unidades es perdida: su costo es dinero que no se recupera.
CREATE OR REPLACE VIEW vista_vencimientos AS
SELECT
  l.ID AS lote_id, p.ID AS producto_id, p.nombre AS producto, c.nombre AS categoria,
  l.fecha_vencimiento,
  l.fecha_vencimiento - INTERVAL (DAY(l.fecha_vencimiento) - 1) DAY AS mes_vencimiento,
  DATEDIFF(l.fecha_vencimiento, CURDATE()) AS dias_para_vencer,
  l.cantidad_actual AS unidades,
  CAST(l.cantidad_actual * l.costo_unitario AS DECIMAL(10,2)) AS costo,
  -- CONVERT y COLLATE: el texto llega igual a cualquier cliente (API, Power BI, Tableau)
  CONVERT(CASE
    WHEN l.fecha_vencimiento < CURDATE()                         THEN 'vencido'
    WHEN DATEDIFF(l.fecha_vencimiento, CURDATE()) <= 7  THEN 'rojo'
    WHEN DATEDIFF(l.fecha_vencimiento, CURDATE()) <= 15 THEN 'amarillo'
    ELSE 'verde'
  END USING utf8mb4) COLLATE utf8mb4_unicode_ci AS semaforo
FROM Lotes l
JOIN Productos p  ON p.ID = l.producto_id
JOIN Categorias c ON c.ID = p.categoria_id
WHERE l.cantidad_actual > 0
  AND l.fecha_vencimiento <= CURDATE() + INTERVAL 30 DAY;

-- 3. Ventas: una fila por producto vendido, con su costo real y su ganancia.
CREATE OR REPLACE VIEW vista_ventas AS
SELECT
  d.ID AS detalle_id, pe.ID AS pedido_id,
  DATE(pe.fecha) AS fecha,
  DATE(pe.fecha) - INTERVAL WEEKDAY(pe.fecha) DAY AS semana,
  DATE(pe.fecha) - INTERVAL (DAY(pe.fecha) - 1) DAY AS mes,
  pe.canal, d.producto_id, p.nombre AS producto, c.nombre AS categoria,
  d.cantidad, d.subtotal AS venta, d.costo,
  d.subtotal - d.costo AS ganancia
FROM Detalle_Pedido d
JOIN Pedidos pe   ON pe.ID = d.pedido_id
JOIN Productos p  ON p.ID = d.producto_id
JOIN Categorias c ON c.ID = p.categoria_id;

-- 4. Inventario por producto: stock, alerta de stock minimo, rotacion y perdida.
CREATE OR REPLACE VIEW vista_inventario AS
SELECT
  p.ID AS producto_id, p.nombre AS producto, c.nombre AS categoria, p.stock_minimo,
  CAST(COALESCE(l.stock, 0) AS INTEGER) AS stock_disponible,
  CONVERT(CASE
    WHEN COALESCE(l.stock, 0) = 0             THEN 'agotado'
    WHEN COALESCE(l.stock, 0) < p.stock_minimo THEN 'bajo'
    ELSE 'ok'
  END USING utf8mb4) COLLATE utf8mb4_unicode_ci AS alerta,
  CAST(COALESCE(v.vendidas_30d, 0) AS INTEGER) AS vendidas_30d,
  -- Rotacion aproximada: lo vendido en 30 dias entre el stock de hoy
  CAST(COALESCE(v.vendidas_30d, 0) / NULLIF(l.stock, 0) AS DECIMAL(10,2)) AS rotacion_30d,
  CAST(COALESCE(v.costo_vendido, 0) AS DECIMAL(10,2)) AS costo_vendido,
  CAST(COALESCE(l.costo_perdido, 0) AS DECIMAL(10,2)) AS costo_perdido
FROM Productos p
JOIN Categorias c ON c.ID = p.categoria_id
LEFT JOIN (SELECT producto_id,
                  SUM(IF(fecha_vencimiento IS NULL OR fecha_vencimiento >= CURDATE(), cantidad_actual, 0)) AS stock,
                  SUM(IF(fecha_vencimiento < CURDATE(), cantidad_actual * costo_unitario, 0)) AS costo_perdido
           FROM Lotes GROUP BY producto_id) l ON l.producto_id = p.ID
LEFT JOIN (SELECT d.producto_id,
                  SUM(IF(pe.fecha >= CURDATE() - INTERVAL 30 DAY, d.cantidad, 0)) AS vendidas_30d,
                  SUM(d.costo) AS costo_vendido
           FROM Detalle_Pedido d JOIN Pedidos pe ON pe.ID = d.pedido_id
           GROUP BY d.producto_id) v ON v.producto_id = p.ID
WHERE p.estado = 'activo';
