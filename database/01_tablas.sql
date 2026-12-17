-- =====================================================================
-- 01 - TABLAS (10 tablas en tercera forma normal)
-- Catalogo: Categorias, Productos, Promociones
-- Inventario: Lotes
-- Ventas: Clientes, Pedidos, Detalle_Pedido
-- Compras: Proveedores, Orden_Compra, Detalle_Orden_Compra
-- =====================================================================
SET NAMES utf8mb4;
CREATE DATABASE IF NOT EXISTS freshmarket CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
USE freshmarket;

-- ----------------------------- CATALOGO ------------------------------
CREATE TABLE Categorias (
  ID          INT AUTO_INCREMENT PRIMARY KEY,
  nombre      VARCHAR(100) NOT NULL UNIQUE,
  descripcion VARCHAR(255) NULL
);

CREATE TABLE Productos (
  ID             INT AUTO_INCREMENT PRIMARY KEY,
  codigo_barra   VARCHAR(50)  NOT NULL UNIQUE,
  nombre         VARCHAR(200) NOT NULL,
  descripcion    VARCHAR(255) NULL,
  precio_publico DECIMAL(10,2) NOT NULL,
  unidad_medida  VARCHAR(20)  NOT NULL DEFAULT 'unidad',
  stock_minimo   INT NOT NULL DEFAULT 0   COMMENT 'Debajo de este valor hay alerta',
  vida_util_dias INT NULL                 COMMENT 'Dias hasta vencer desde que llega; NULL = no vence',
  estado         ENUM('activo','inactivo') NOT NULL DEFAULT 'activo',
  categoria_id   INT NOT NULL,
  FOREIGN KEY (categoria_id) REFERENCES Categorias (ID),
  CHECK (precio_publico > 0)
);

CREATE TABLE Promociones (
  ID             INT AUTO_INCREMENT PRIMARY KEY,
  producto_id    INT NOT NULL,
  tipo_descuento ENUM('porcentaje','fijo') NOT NULL COMMENT 'porcentaje: 20 = 20 %; fijo: monto que se resta',
  valor          DECIMAL(10,2) NOT NULL,
  fecha_inicio   DATE NOT NULL,
  fecha_fin      DATE NOT NULL,
  FOREIGN KEY (producto_id) REFERENCES Productos (ID),
  CHECK (valor > 0),
  CHECK (fecha_fin >= fecha_inicio)
);

-- ----------------------------- INVENTARIO ----------------------------
-- Cada entrega de mercancia es un lote con su propia fecha de vencimiento.
CREATE TABLE Lotes (
  ID                INT AUTO_INCREMENT PRIMARY KEY,
  producto_id       INT NOT NULL,
  fecha_ingreso     DATE NOT NULL,
  fecha_vencimiento DATE NULL COMMENT 'NULL = no vence',
  cantidad_inicial  INT NOT NULL,
  cantidad_actual   INT NOT NULL,
  costo_unitario    DECIMAL(10,2) NOT NULL,
  FOREIGN KEY (producto_id) REFERENCES Productos (ID),
  CHECK (cantidad_actual >= 0 AND cantidad_actual <= cantidad_inicial),
  INDEX ix_lotes_fefo (producto_id, fecha_vencimiento)
);

-- ----------------------------- VENTAS --------------------------------
CREATE TABLE Clientes (
  ID       INT AUTO_INCREMENT PRIMARY KEY,
  nombre   VARCHAR(150) NOT NULL,
  email    VARCHAR(150) NOT NULL UNIQUE,
  telefono VARCHAR(20) NULL
);

-- canal 'app' = pedido a domicilio; 'tienda' = venta en caja (cliente opcional)
CREATE TABLE Pedidos (
  ID                INT AUTO_INCREMENT PRIMARY KEY,
  cliente_id        INT NULL,
  canal             ENUM('app','tienda') NOT NULL,
  fecha             DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  estado            ENUM('pendiente','preparando','enviado','entregado') NOT NULL DEFAULT 'pendiente',
  metodo_pago       ENUM('efectivo','tarjeta','yappy') NOT NULL,
  direccion_entrega VARCHAR(200) NULL COMMENT 'Solo pedidos de la app',
  FOREIGN KEY (cliente_id) REFERENCES Clientes (ID)
);

-- subtotal y el total del pedido no se guardan a mano: subtotal lo calcula MariaDB
-- y el total es SUM(subtotal). costo = lo que costaron los lotes que se usaron.
CREATE TABLE Detalle_Pedido (
  ID              INT AUTO_INCREMENT PRIMARY KEY,
  pedido_id       INT NOT NULL,
  producto_id     INT NOT NULL,
  cantidad        INT NOT NULL,
  precio_unitario DECIMAL(10,2) NOT NULL,
  descuento       DECIMAL(10,2) NOT NULL DEFAULT 0,
  subtotal        DECIMAL(10,2) AS (cantidad * precio_unitario - descuento) STORED,
  costo           DECIMAL(10,2) NOT NULL,
  FOREIGN KEY (pedido_id)   REFERENCES Pedidos (ID),
  FOREIGN KEY (producto_id) REFERENCES Productos (ID),
  CHECK (cantidad > 0)
);

-- ----------------------------- COMPRAS -------------------------------
CREATE TABLE Proveedores (
  ID       INT AUTO_INCREMENT PRIMARY KEY,
  nombre   VARCHAR(200) NOT NULL,
  rut_nif  VARCHAR(20)  NOT NULL UNIQUE,
  contacto VARCHAR(150) NULL,
  telefono VARCHAR(20)  NULL,
  email    VARCHAR(150) NULL
);

-- numero_referencia es el numero que pone el proveedor: impide cargar dos veces la misma orden
CREATE TABLE Orden_Compra (
  ID                INT AUTO_INCREMENT PRIMARY KEY,
  proveedor_id      INT NOT NULL,
  numero_referencia VARCHAR(50) NOT NULL,
  fecha             DATE NOT NULL,
  estado            ENUM('pendiente','recibida') NOT NULL DEFAULT 'pendiente',
  FOREIGN KEY (proveedor_id) REFERENCES Proveedores (ID),
  UNIQUE (proveedor_id, numero_referencia)
);

CREATE TABLE Detalle_Orden_Compra (
  ID              INT AUTO_INCREMENT PRIMARY KEY,
  orden_compra_id INT NOT NULL,
  producto_id     INT NOT NULL,
  cantidad        INT NOT NULL,
  costo_unitario  DECIMAL(10,2) NOT NULL,
  FOREIGN KEY (orden_compra_id) REFERENCES Orden_Compra (ID),
  FOREIGN KEY (producto_id)     REFERENCES Productos (ID),
  CHECK (cantidad > 0)
);
