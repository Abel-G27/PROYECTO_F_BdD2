-- Prepara la prueba de JMeter: 10 productos exclusivos con mucho stock,
-- para no gastar el inventario de los datos de ejemplo. Borra antes una carga anterior.
SET NAMES utf8mb4;
USE freshmarket;
SOURCE /proyecto/tests/jmeter/limpiar_carga.sql;

INSERT INTO Categorias (nombre) VALUES ('Carga');
SET @cat = LAST_INSERT_ID();
INSERT INTO Productos (codigo_barra, nombre, precio_publico, categoria_id)
SELECT CONCAT('CARGA-', seq), CONCAT('Producto de carga ', seq), 1.00, @cat FROM seq_1_to_10;
-- Dos lotes por producto con distinto vencimiento, para que FEFO trabaje
INSERT INTO Lotes (producto_id, fecha_ingreso, fecha_vencimiento, cantidad_inicial, cantidad_actual, costo_unitario)
SELECT p.ID, CURDATE(), CURDATE() + INTERVAL s.seq * 10 DAY, 50000, 50000, 0.50
FROM Productos p JOIN seq_1_to_2 s WHERE p.categoria_id = @cat;

SELECT COUNT(*) AS productos_de_carga, (SELECT SUM(cantidad_actual) FROM Lotes l JOIN Productos p ON p.ID = l.producto_id
  WHERE p.categoria_id = @cat) AS unidades_en_stock
FROM Productos WHERE categoria_id = @cat;
