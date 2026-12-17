-- Borra todo lo que creo la prueba de JMeter (asi no aparece en los tableros).
SET NAMES utf8mb4;
USE freshmarket;
CREATE OR REPLACE TEMPORARY TABLE pedidos_carga AS
  SELECT DISTINCT d.pedido_id FROM Detalle_Pedido d JOIN Productos p ON p.ID = d.producto_id
  JOIN Categorias c ON c.ID = p.categoria_id WHERE c.nombre = 'Carga';
DELETE FROM Detalle_Pedido WHERE pedido_id IN (SELECT pedido_id FROM pedidos_carga);
DELETE FROM Pedidos WHERE ID IN (SELECT pedido_id FROM pedidos_carga);
DELETE l FROM Lotes l JOIN Productos p ON p.ID = l.producto_id JOIN Categorias c ON c.ID = p.categoria_id WHERE c.nombre = 'Carga';
DELETE p FROM Productos p JOIN Categorias c ON c.ID = p.categoria_id WHERE c.nombre = 'Carga';
DELETE FROM Categorias WHERE nombre = 'Carga';
DROP TEMPORARY TABLE pedidos_carga;
