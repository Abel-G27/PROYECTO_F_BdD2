-- =====================================================================
-- PRUEBAS DE LA BASE DE DATOS
-- Ejecutar:  docker compose exec db mariadb -ufreshmarket -pfreshmarket freshmarket
--              -e "source /proyecto/tests/base_datos/pruebas.sql"
-- Usa un producto de prueba propio y lo borra al final: no cambia los datos de ejemplo.
-- Resultado esperado al final: todas las filas con OK y "fallas = 0".
-- =====================================================================
SET NAMES utf8mb4;
USE freshmarket;
CREATE OR REPLACE TEMPORARY TABLE resultados (n INT AUTO_INCREMENT PRIMARY KEY, prueba VARCHAR(90), resultado VARCHAR(10));

-- 1. Estructura
INSERT INTO resultados (prueba, resultado) SELECT '10 tablas',
  IF(COUNT(*) = 10, 'OK', 'FALLA') FROM information_schema.TABLES WHERE TABLE_SCHEMA = 'freshmarket' AND TABLE_TYPE = 'BASE TABLE';
INSERT INTO resultados (prueba, resultado) SELECT '4 vistas',
  IF(COUNT(*) = 4, 'OK', 'FALLA') FROM information_schema.VIEWS WHERE TABLE_SCHEMA = 'freshmarket';
INSERT INTO resultados (prueba, resultado) SELECT '3 procedimientos',
  IF(COUNT(*) = 3, 'OK', 'FALLA') FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = 'freshmarket' AND ROUTINE_TYPE = 'PROCEDURE';

-- 2. Precios con promocion (datos de ejemplo). Se compara contra precio_publico,
--    porque el ETL puede cambiar el precio de algunos productos.
INSERT INTO resultados (prueba, resultado) SELECT 'Catalogo: yogurt con 20 % de descuento',
  IF(c.precio_final = ROUND(p.precio_publico * 0.80, 2), 'OK', 'FALLA')
  FROM vista_catalogo_app c JOIN Productos p ON p.ID = c.ID WHERE c.ID = 5;
INSERT INTO resultados (prueba, resultado) SELECT 'Catalogo: pan de molde con $0.30 menos',
  IF(c.precio_final = p.precio_publico - 0.30, 'OK', 'FALLA')
  FROM vista_catalogo_app c JOIN Productos p ON p.ID = c.ID WHERE c.ID = 10;
INSERT INTO resultados (prueba, resultado) SELECT 'Catalogo: la promocion vencida del banano no aplica',
  IF(precio_final = precio_publico AND tipo_descuento IS NULL, 'OK', 'FALLA') FROM vista_catalogo_app WHERE ID = 1;
CALL calcular_precio_con_promo(5, 3, @unitario, @descuento, @total);
SET @final = (SELECT precio_final FROM vista_catalogo_app WHERE ID = 5);
INSERT INTO resultados (prueba, resultado) SELECT 'Procedimiento de precio: 3 yogures = 3 x precio con promocion',
  IF(@total = 3 * @final AND @descuento = 3 * (@unitario - @final) AND @descuento > 0, 'OK', 'FALLA');

-- 3. Producto de prueba con tres lotes: uno vencido, uno que vence en 5 dias y otro en 20
INSERT INTO Categorias (nombre) VALUES ('PRUEBAS');
SET @cat = LAST_INSERT_ID();
INSERT INTO Productos (codigo_barra, nombre, precio_publico, stock_minimo, vida_util_dias, categoria_id)
VALUES ('PRUEBA-1', 'Producto de prueba', 2.00, 10, 15, @cat);
SET @prod = LAST_INSERT_ID();
INSERT INTO Lotes (producto_id, fecha_ingreso, fecha_vencimiento, cantidad_inicial, cantidad_actual, costo_unitario) VALUES
 (@prod, CURDATE() - INTERVAL 10 DAY, CURDATE() - INTERVAL 1 DAY, 5, 5, 1.00);
SET @vencido = LAST_INSERT_ID();
INSERT INTO Lotes (producto_id, fecha_ingreso, fecha_vencimiento, cantidad_inicial, cantidad_actual, costo_unitario) VALUES
 (@prod, CURDATE(), CURDATE() + INTERVAL 20 DAY, 10, 10, 1.20);
SET @tarde = LAST_INSERT_ID();
INSERT INTO Lotes (producto_id, fecha_ingreso, fecha_vencimiento, cantidad_inicial, cantidad_actual, costo_unitario) VALUES
 (@prod, CURDATE(), CURDATE() + INTERVAL 5 DAY, 3, 3, 1.00);
SET @pronto = LAST_INSERT_ID();

INSERT INTO resultados (prueba, resultado) SELECT 'Catalogo: el lote vencido no cuenta como stock (13)',
  IF(stock_disponible = 13, 'OK', 'FALLA') FROM vista_catalogo_app WHERE ID = @prod;
INSERT INTO resultados (prueba, resultado) SELECT 'Vencimientos: semaforo vencido, rojo y verde',
  IF(SUM(lote_id = @vencido AND semaforo = 'vencido') + SUM(lote_id = @pronto AND semaforo = 'rojo')
     + SUM(lote_id = @tarde AND semaforo = 'verde') = 3, 'OK', 'FALLA')
  FROM vista_vencimientos WHERE producto_id = @prod;
INSERT INTO resultados (prueba, resultado) SELECT 'Inventario: perdida del lote vencido = 5.00',
  IF(costo_perdido = 5.00, 'OK', 'FALLA') FROM vista_inventario WHERE producto_id = @prod;

-- 4. FEFO: un pedido de 5 unidades toma 3 del lote que vence en 5 dias y 2 del de 20 dias
CALL procesar_pedido('tienda', NULL, NULL, 'efectivo', JSON_ARRAY(JSON_OBJECT('producto_id', @prod, 'cantidad', 5)));
SET @pedido = (SELECT MAX(pedido_id) FROM Detalle_Pedido WHERE producto_id = @prod);
INSERT INTO resultados (prueba, resultado) SELECT 'FEFO: lote de 5 dias queda en 0',
  IF(cantidad_actual = 0, 'OK', 'FALLA') FROM Lotes WHERE ID = @pronto;
INSERT INTO resultados (prueba, resultado) SELECT 'FEFO: lote de 20 dias queda en 8',
  IF(cantidad_actual = 8, 'OK', 'FALLA') FROM Lotes WHERE ID = @tarde;
INSERT INTO resultados (prueba, resultado) SELECT 'FEFO: el lote vencido no se vende (sigue en 5)',
  IF(cantidad_actual = 5, 'OK', 'FALLA') FROM Lotes WHERE ID = @vencido;
INSERT INTO resultados (prueba, resultado) SELECT 'Pedido: subtotal 10.00 y costo real 5.40 (3x1.00 + 2x1.20)',
  IF(subtotal = 10.00 AND costo = 5.40, 'OK', 'FALLA') FROM Detalle_Pedido WHERE pedido_id = @pedido;
INSERT INTO resultados (prueba, resultado) SELECT 'Pedido en tienda nace entregado',
  IF(estado = 'entregado', 'OK', 'FALLA') FROM Pedidos WHERE ID = @pedido;
INSERT INTO resultados (prueba, resultado) SELECT 'Inventario: alerta bajo (8 de minimo 10)',
  IF(alerta = 'bajo' AND stock_disponible = 8, 'OK', 'FALLA') FROM vista_inventario WHERE producto_id = @prod;

-- 5. Errores: no se guarda nada
SET @pedidos_antes = (SELECT COUNT(*) FROM Pedidos);
DELIMITER //
BEGIN NOT ATOMIC
  DECLARE CONTINUE HANDLER FOR SQLEXCEPTION GET DIAGNOSTICS CONDITION 1 @error = MESSAGE_TEXT;
  SET @error = NULL;
  CALL procesar_pedido('tienda', NULL, NULL, 'efectivo', JSON_ARRAY(JSON_OBJECT('producto_id', @prod, 'cantidad', 100)));
END //
DELIMITER ;
INSERT INTO resultados (prueba, resultado) SELECT 'Stock insuficiente: error STOCK_INSUFICIENTE',
  IF(@error LIKE 'STOCK_INSUFICIENTE%', 'OK', 'FALLA');
INSERT INTO resultados (prueba, resultado) SELECT 'Stock insuficiente: no se crea el pedido ni cambia el stock',
  IF((SELECT COUNT(*) FROM Pedidos) = @pedidos_antes AND (SELECT cantidad_actual FROM Lotes WHERE ID = @tarde) = 8, 'OK', 'FALLA');

DELIMITER //
BEGIN NOT ATOMIC
  DECLARE CONTINUE HANDLER FOR SQLEXCEPTION GET DIAGNOSTICS CONDITION 1 @error = MESSAGE_TEXT;
  SET @error = NULL;
  CALL procesar_pedido('app', NULL, NULL, 'tarjeta', JSON_ARRAY(JSON_OBJECT('producto_id', @prod, 'cantidad', 1)));
END //
DELIMITER ;
INSERT INTO resultados (prueba, resultado) SELECT 'Pedido de la app sin cliente: error DATOS_INVALIDOS',
  IF(@error LIKE 'DATOS_INVALIDOS%', 'OK', 'FALLA');

-- 6. Recibir una orden de compra crea el lote con su vencimiento
INSERT INTO Orden_Compra (proveedor_id, numero_referencia, fecha) VALUES (1, 'PRUEBA-OC-1', CURDATE());
SET @orden = LAST_INSERT_ID();
INSERT INTO Detalle_Orden_Compra (orden_compra_id, producto_id, cantidad, costo_unitario) VALUES (@orden, @prod, 7, 1.10);
CALL recibir_orden_compra(@orden);
INSERT INTO resultados (prueba, resultado) SELECT 'Recibir orden: lote de 7 que vence en 15 dias',
  IF(COUNT(*) = 1, 'OK', 'FALLA') FROM Lotes
  WHERE producto_id = @prod AND cantidad_inicial = 7 AND fecha_vencimiento = CURDATE() + INTERVAL 15 DAY;
INSERT INTO resultados (prueba, resultado) SELECT 'Recibir orden: la orden queda recibida',
  IF(estado = 'recibida', 'OK', 'FALLA') FROM Orden_Compra WHERE ID = @orden;
DELIMITER //
BEGIN NOT ATOMIC
  DECLARE CONTINUE HANDLER FOR SQLEXCEPTION GET DIAGNOSTICS CONDITION 1 @error = MESSAGE_TEXT;
  SET @error = NULL;
  CALL recibir_orden_compra(@orden);
END //
DELIMITER ;
INSERT INTO resultados (prueba, resultado) SELECT 'Recibir orden dos veces: error CONFLICTO',
  IF(@error LIKE 'CONFLICTO%', 'OK', 'FALLA');

-- Limpieza: borra todo lo creado por estas pruebas
DELETE FROM Detalle_Pedido WHERE producto_id = @prod;
DELETE FROM Pedidos WHERE ID = @pedido;
DELETE FROM Detalle_Orden_Compra WHERE orden_compra_id = @orden;
DELETE FROM Orden_Compra WHERE ID = @orden;
DELETE FROM Lotes WHERE producto_id = @prod;
DELETE FROM Productos WHERE ID = @prod;
DELETE FROM Categorias WHERE ID = @cat;

SELECT n, prueba, resultado FROM resultados ORDER BY n;
SELECT SUM(resultado = 'OK') AS pruebas_ok, SUM(resultado <> 'OK') AS fallas FROM resultados;
