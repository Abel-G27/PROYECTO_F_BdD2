"""ETL de compras a proveedores de FreshMarket.

EXTRACT   lee los archivos CSV de la carpeta datos/
TRANSFORM limpia y valida cada fila; calcula el precio de venta
LOAD      guarda proveedores, productos y ordenes de compra en MariaDB (una transaccion)

Uso:
  python etl.py               se ejecuta una vez
  python etl.py --programado  queda activo y se ejecuta todos los dias a ETL_HORA (02:00)
"""
import logging
import math
import os
import sys
import time
from datetime import datetime, timedelta
from pathlib import Path

import warnings

warnings.filterwarnings("ignore", category=DeprecationWarning)  # aviso de pandas sobre pyarrow
import mysql.connector  # noqa: E402
import pandas as pd  # noqa: E402

CARPETA = Path(__file__).resolve().parent
MARGEN = 0.45  # precio de venta = costo + 45 %, redondeado hacia arriba a 5 centavos

log = logging.getLogger("etl")


def preparar_log():
    (CARPETA / "logs").mkdir(exist_ok=True)
    archivo = CARPETA / "logs" / f"etl_{datetime.now():%Y-%m-%d}.log"
    log.handlers.clear()
    log.setLevel(logging.INFO)
    for h in (logging.StreamHandler(sys.stdout), logging.FileHandler(archivo, encoding="utf-8")):
        h.setFormatter(logging.Formatter("%(asctime)s %(levelname)s %(message)s", "%Y-%m-%d %H:%M:%S"))
        log.addHandler(h)


def conectar():
    return mysql.connector.connect(
        host=os.environ.get("DB_HOST", "localhost"),
        port=int(os.environ.get("DB_PORT", 33917)),
        user=os.environ.get("DB_USER", "freshmarket"),
        password=os.environ.get("DB_PASSWORD", "freshmarket"),
        database=os.environ.get("DB_NAME", "freshmarket"),
        autocommit=False,
    )


# ----------------------------------------------------------------- EXTRACT
def extraer():
    archivos = sorted((CARPETA / "datos").glob("*.csv"))
    tablas = []
    for a in archivos:
        df = pd.read_csv(a, dtype=str, keep_default_na=False)  # todo como texto: se valida despues
        df["fila"] = df.index + 2  # numero de fila en el archivo (la 1 es el encabezado)
        df["archivo"] = a.name
        tablas.append(df)
    return pd.concat(tablas, ignore_index=True) if tablas else pd.DataFrame()


# ----------------------------------------------------------------- TRANSFORM
def limpiar_texto(valor):
    return " ".join(str(valor).split())  # quita espacios de sobra


def a_numero(valor, campo):
    texto = str(valor).strip().replace("$", "").replace(",", ".")
    try:
        return float(texto)
    except ValueError:
        raise ValueError(f"{campo} no es un numero: '{valor}'") from None


def a_fecha(valor):
    for formato in ("%Y-%m-%d", "%d/%m/%Y"):
        try:
            return datetime.strptime(str(valor).strip(), formato).date()
        except ValueError:
            pass
    raise ValueError(f"fecha no valida: {valor}")


def precio_venta(costo):
    return math.ceil(round(costo * (1 + MARGEN) / 0.05, 6)) * 0.05


def transformar(crudo, categorias):
    """Devuelve (filas validas, filas rechazadas con su motivo)."""
    validas, rechazadas = [], []
    for _, f in crudo.iterrows():
        try:
            codigo = str(f["codigo_barra"]).strip()
            if not codigo.isdigit():
                raise ValueError("codigo_barra vacio o con letras")
            categoria = limpiar_texto(f["categoria"])
            if categoria.lower() not in categorias:
                raise ValueError(f"la categoria '{categoria}' no existe")
            costo = a_numero(f["costo_unitario"], "costo_unitario")
            if costo <= 0:
                raise ValueError("costo_unitario debe ser mayor que cero")
            cantidad = a_numero(f["cantidad"], "cantidad")
            if cantidad <= 0 or not cantidad.is_integer():
                raise ValueError("cantidad debe ser un entero mayor que cero")
            vida = str(f["vida_util_dias"]).strip()
            validas.append({
                "rut": limpiar_texto(f["rut_proveedor"]).upper(),
                "proveedor": limpiar_texto(f["proveedor"]),
                "numero_orden": limpiar_texto(f["numero_orden"]).upper(),
                "fecha_orden": a_fecha(f["fecha_orden"]),
                "codigo_barra": codigo,
                "producto": limpiar_texto(f["producto"]),
                "categoria_id": categorias[categoria.lower()],
                "unidad": limpiar_texto(f["unidad"]).lower() or "unidad",
                "vida_util_dias": int(vida) if vida else None,
                "costo": round(costo, 2),
                "cantidad": int(cantidad),
                "precio_publico": round(precio_venta(costo), 2),
            })
        except (ValueError, KeyError) as e:
            rechazadas.append({"archivo": f["archivo"], "fila": f["fila"], "motivo": str(e)})
    return validas, rechazadas


# ----------------------------------------------------------------- LOAD
def cargar(cx, filas):
    """Guarda todo en una transaccion. Una orden que ya existe no se vuelve a cargar."""
    cur = cx.cursor()
    resumen = {"proveedores nuevos": 0, "productos nuevos": 0, "precios actualizados": 0,
               "ordenes nuevas": 0, "ordenes ya cargadas": 0}

    # Proveedores y productos (insertar o actualizar)
    for f in filas:
        cur.execute("SELECT ID FROM Proveedores WHERE rut_nif = %s", (f["rut"],))
        proveedor = cur.fetchone()
        if proveedor is None:
            cur.execute("INSERT INTO Proveedores (nombre, rut_nif) VALUES (%s, %s)", (f["proveedor"], f["rut"]))
            f["proveedor_id"] = cur.lastrowid
            resumen["proveedores nuevos"] += 1
        else:
            f["proveedor_id"] = proveedor[0]

        cur.execute("SELECT ID, precio_publico FROM Productos WHERE codigo_barra = %s", (f["codigo_barra"],))
        producto = cur.fetchone()
        if producto is None:
            cur.execute(
                "INSERT INTO Productos (codigo_barra, nombre, precio_publico, unidad_medida, vida_util_dias, categoria_id)"
                " VALUES (%s, %s, %s, %s, %s, %s)",
                (f["codigo_barra"], f["producto"], f["precio_publico"], f["unidad"], f["vida_util_dias"], f["categoria_id"]))
            f["producto_id"] = cur.lastrowid
            resumen["productos nuevos"] += 1
        else:
            f["producto_id"] = producto[0]
            if float(producto[1]) != f["precio_publico"]:
                cur.execute("UPDATE Productos SET precio_publico = %s WHERE ID = %s", (f["precio_publico"], producto[0]))
                resumen["precios actualizados"] += 1

    # Ordenes de compra: una por (proveedor, numero_orden)
    ordenes = {}
    for f in filas:
        ordenes.setdefault((f["proveedor_id"], f["numero_orden"]), []).append(f)
    for (proveedor_id, numero), lineas in ordenes.items():
        cur.execute("SELECT ID FROM Orden_Compra WHERE proveedor_id = %s AND numero_referencia = %s", (proveedor_id, numero))
        if cur.fetchone():
            resumen["ordenes ya cargadas"] += 1
            continue
        cur.execute("INSERT INTO Orden_Compra (proveedor_id, numero_referencia, fecha) VALUES (%s, %s, %s)",
                    (proveedor_id, numero, lineas[0]["fecha_orden"]))
        orden_id = cur.lastrowid
        for f in lineas:
            cur.execute("INSERT INTO Detalle_Orden_Compra (orden_compra_id, producto_id, cantidad, costo_unitario)"
                        " VALUES (%s, %s, %s, %s)", (orden_id, f["producto_id"], f["cantidad"], f["costo"]))
        resumen["ordenes nuevas"] += 1
        log.info("LOAD      orden %s cargada con id %d (%d productos)", numero, orden_id, len(lineas))
    cx.commit()
    return resumen


def ejecutar():
    preparar_log()
    inicio = time.time()
    cx = None
    try:
        log.info("=== Inicio del ETL ===")
        crudo = extraer()
        log.info("EXTRACT   %d filas leidas de la carpeta datos/", len(crudo))
        if crudo.empty:
            log.info("=== No hay archivos para procesar ===")
            return 0
        cx = conectar()
        cur = cx.cursor()
        cur.execute("SELECT LOWER(nombre), ID FROM Categorias")
        categorias = dict(cur.fetchall())
        validas, rechazadas = transformar(crudo, categorias)
        log.info("TRANSFORM %d validas, %d rechazadas", len(validas), len(rechazadas))
        for r in rechazadas:
            log.warning("RECHAZADA %s fila %s: %s", r["archivo"], r["fila"], r["motivo"])
        for clave, valor in cargar(cx, validas).items():
            log.info("LOAD      %-20s %d", clave, valor)
        log.info("=== ETL terminado en %.1f s ===", time.time() - inicio)
        return 0
    except Exception as e:
        if cx is not None:
            cx.rollback()  # no queda nada a medias
        log.error("=== ETL FALLIDO, no se guardo ningun cambio: %s ===", e)
        return 1
    finally:
        if cx is not None:
            cx.close()


def esperar_hasta(hora):
    """Duerme hasta la proxima vez que el reloj marque hora (HH:MM)."""
    h, m = map(int, hora.split(":"))
    ahora = datetime.now()
    siguiente = ahora.replace(hour=h, minute=m, second=0, microsecond=0)
    if siguiente <= ahora:
        siguiente += timedelta(days=1)
    print(f"Proxima ejecucion del ETL: {siguiente:%Y-%m-%d %H:%M}", flush=True)
    time.sleep((siguiente - ahora).total_seconds())


if __name__ == "__main__":
    if "--programado" in sys.argv:
        while True:
            esperar_hasta(os.environ.get("ETL_HORA", "02:00"))
            ejecutar()
    sys.exit(ejecutar())
