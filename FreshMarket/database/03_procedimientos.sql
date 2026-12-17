-- =====================================================================
-- 03 - PROCEDIMIENTOS ALMACENADOS (3)
-- Los errores de negocio usan SIGNAL con el formato 'CODIGO: mensaje'.
-- La API convierte el CODIGO en un estado HTTP (400, 404 o 409).
-- =====================================================================
SET NAMES utf8mb4;
USE freshmarket;
DELIMITER //

-- 1. Precio de N unidades de un producto con la promocion vigente.
--    Toma el precio unitario final de vista_catalogo_app: asi la app y los pedidos
--    siempre usan el mismo precio.
CREATE OR REPLACE PROCEDURE calcular_precio_con_promo(
  IN  p_producto_id     INT,
  IN  p_cantidad        INT,
  OUT p_precio_unitario DECIMAL(10,2),   -- precio normal de una unidad
  OUT p_descuento       DECIMAL(10,2),   -- descuento de toda la cantidad
  OUT p_total           DECIMAL(10,2)    -- lo que se paga
)
BEGIN
  DECLARE v_precio_final DECIMAL(10,2) DEFAULT NULL;
  SET p_precio_unitario = NULL;

  SELECT precio_publico, precio_final INTO p_precio_unitario, v_precio_final
  FROM vista_catalogo_app WHERE ID = p_producto_id;

  IF p_precio_unitario IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'NO_ENCONTRADO: el producto no existe o esta inactivo';
  END IF;
  IF p_cantidad IS NULL OR p_cantidad < 1 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'DATOS_INVALIDOS: la cantidad debe ser mayor que cero';
  END IF;

  SET p_descuento = p_cantidad * (p_precio_unitario - v_precio_final);
  SET p_total     = p_cantidad * v_precio_final;
END //

-- 2. Registra un pedido y descuenta el stock con FEFO
--    (First Expired, First Out: sale primero el lote que vence primero).
--    p_productos: '[{"producto_id": 1, "cantidad": 2}, ...]'
--    Todo ocurre en una transaccion: si un producto falla, no se guarda nada.
CREATE OR REPLACE PROCEDURE procesar_pedido(
  IN p_canal       VARCHAR(10),
  IN p_cliente_id  INT,
  IN p_direccion   VARCHAR(200),
  IN p_metodo_pago VARCHAR(20),
  IN p_productos   JSON
)
BEGIN
  DECLARE v_pedido_id INT;
  DECLARE v_stock, v_pendiente, v_lote, v_disponible, v_tomar INT;
  DECLARE v_costo_lote, v_costo, v_precio, v_descuento, v_total DECIMAL(10,2);
  DECLARE v_msg VARCHAR(200);

  -- Ante cualquier error: deshacer todo y devolver el error a quien llamo
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    RESIGNAL;
  END;

  IF p_productos IS NULL OR JSON_LENGTH(p_productos) = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'DATOS_INVALIDOS: el pedido no tiene productos';
  END IF;
  IF p_canal = 'app' AND (p_cliente_id IS NULL OR p_direccion IS NULL) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'DATOS_INVALIDOS: un pedido de la app necesita cliente_id y direccion_entrega';
  END IF;

  -- READ COMMITTED: cada lectura ve el stock que otros pedidos ya confirmaron
  SET TRANSACTION ISOLATION LEVEL READ COMMITTED;
  START TRANSACTION;

  -- En tienda el cliente se lleva la compra en el momento: nace 'entregado'
  INSERT INTO Pedidos (cliente_id, canal, estado, metodo_pago, direccion_entrega)
  VALUES (p_cliente_id, p_canal, IF(p_canal = 'tienda', 'entregado', 'pendiente'), p_metodo_pago, p_direccion);
  SET v_pedido_id = LAST_INSERT_ID();

  -- Un producto a la vez, siempre en orden de ID: dos pedidos simultaneos bloquean
  -- los lotes en el mismo orden y no se traban entre si
  FOR item IN (
    SELECT producto_id, SUM(cantidad) AS cantidad
    FROM JSON_TABLE(p_productos, '$[*]' COLUMNS (
           producto_id INT PATH '$.producto_id',
           cantidad    INT PATH '$.cantidad')) j
    GROUP BY producto_id ORDER BY producto_id
  ) DO
    CALL calcular_precio_con_promo(item.producto_id, item.cantidad, v_precio, v_descuento, v_total);

    -- FOR UPDATE bloquea los lotes del producto hasta el COMMIT: otro pedido del mismo
    -- producto espera aqui y luego ve el stock ya descontado
    SELECT COALESCE(SUM(cantidad_actual), 0) INTO v_stock
    FROM Lotes
    WHERE producto_id = item.producto_id
      AND (fecha_vencimiento IS NULL OR fecha_vencimiento >= CURDATE())
    FOR UPDATE;

    IF v_stock < item.cantidad THEN
      SET v_msg = CONCAT('STOCK_INSUFICIENTE: no hay suficiente stock del producto ', item.producto_id,
                         ' (pedido ', item.cantidad, ', disponible ', v_stock, ')');
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
    END IF;

    -- FEFO: tomar del lote que vence primero; los que no vencen (NULL) van al final
    SET v_pendiente = item.cantidad, v_costo = 0;
    WHILE v_pendiente > 0 DO
      SELECT ID, cantidad_actual, costo_unitario INTO v_lote, v_disponible, v_costo_lote
      FROM Lotes
      WHERE producto_id = item.producto_id AND cantidad_actual > 0
        AND (fecha_vencimiento IS NULL OR fecha_vencimiento >= CURDATE())
      ORDER BY fecha_vencimiento IS NULL, fecha_vencimiento, ID
      LIMIT 1
      FOR UPDATE;

      SET v_tomar = LEAST(v_pendiente, v_disponible);
      UPDATE Lotes SET cantidad_actual = cantidad_actual - v_tomar WHERE ID = v_lote;
      SET v_costo     = v_costo + v_tomar * v_costo_lote;
      SET v_pendiente = v_pendiente - v_tomar;
    END WHILE;

    INSERT INTO Detalle_Pedido (pedido_id, producto_id, cantidad, precio_unitario, descuento, costo)
    VALUES (v_pedido_id, item.producto_id, item.cantidad, v_precio, v_descuento, v_costo);
  END FOR;

  COMMIT;
  SELECT v_pedido_id AS pedido_id;
END //

-- 3. Recibe una orden de compra: crea un lote por cada producto de la orden.
--    El vencimiento se calcula con la vida util del producto.
CREATE OR REPLACE PROCEDURE recibir_orden_compra(IN p_orden_id INT)
BEGIN
  DECLARE v_estado VARCHAR(20) DEFAULT NULL;
  DECLARE v_lotes  INT;

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    RESIGNAL;
  END;

  START TRANSACTION;
  SELECT estado INTO v_estado FROM Orden_Compra WHERE ID = p_orden_id FOR UPDATE;

  IF v_estado IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'NO_ENCONTRADO: la orden de compra no existe';
  END IF;
  IF v_estado = 'recibida' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'CONFLICTO: la orden ya fue recibida';
  END IF;

  INSERT INTO Lotes (producto_id, fecha_ingreso, fecha_vencimiento, cantidad_inicial, cantidad_actual, costo_unitario)
  SELECT d.producto_id, CURDATE(),
         CURDATE() + INTERVAL p.vida_util_dias DAY,   -- NULL si el producto no vence
         d.cantidad, d.cantidad, d.costo_unitario
  FROM Detalle_Orden_Compra d
  JOIN Productos p ON p.ID = d.producto_id
  WHERE d.orden_compra_id = p_orden_id;
  SET v_lotes = ROW_COUNT();

  UPDATE Orden_Compra SET estado = 'recibida' WHERE ID = p_orden_id;
  COMMIT;
  SELECT p_orden_id AS orden_id, v_lotes AS lotes_creados;
END //

DELIMITER ;
