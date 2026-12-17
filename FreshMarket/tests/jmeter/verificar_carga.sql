-- Despues de JMeter: lo vendido debe ser igual a lo descontado de los lotes.
-- Si coinciden, ningun pedido simultaneo se perdio ni desconto de mas.
SET NAMES utf8mb4;
USE freshmarket;
SELECT
  (SELECT COUNT(DISTINCT d.pedido_id) FROM Detalle_Pedido d JOIN Productos p ON p.ID = d.producto_id
   JOIN Categorias c ON c.ID = p.categoria_id WHERE c.nombre = 'Carga') AS pedidos_creados,
  (SELECT COALESCE(SUM(d.cantidad), 0) FROM Detalle_Pedido d JOIN Productos p ON p.ID = d.producto_id
   JOIN Categorias c ON c.ID = p.categoria_id WHERE c.nombre = 'Carga') AS unidades_vendidas,
  (SELECT COALESCE(SUM(l.cantidad_inicial - l.cantidad_actual), 0) FROM Lotes l JOIN Productos p ON p.ID = l.producto_id
   JOIN Categorias c ON c.ID = p.categoria_id WHERE c.nombre = 'Carga') AS unidades_descontadas;
