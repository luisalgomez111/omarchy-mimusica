#!/usr/bin/env python3
"""Lee texto del portapapeles de Wayland fuera del shell, con límites.

Solo devuelve una transferencia completa y UTF-8 válida. El contenido y los
errores del proveedor nunca se registran ni se escriben a disco.
"""
import argparse
import ctypes
import json
import os
import resource
import selectors
import signal
import subprocess
import sys
import time

MAX_BYTES = 64 * 1024
TIMEOUT_SECONDS = 1.5


class ErrorPortapapeles(Exception):
    pass


def limites_hijo(padre):
    if ctypes.CDLL(None, use_errno=True).prctl(1, signal.SIGKILL, 0, 0, 0) != 0:
        raise OSError("No se pudo supervisar el lector del portapapeles")
    if padre != os.getppid():
        os.kill(os.getpid(), signal.SIGKILL)
    resource.setrlimit(resource.RLIMIT_AS, (128 * 1024 * 1024,) * 2)
    resource.setrlimit(resource.RLIMIT_CPU, (2, 2))
    resource.setrlimit(resource.RLIMIT_CORE, (0, 0))


def leer(primario=False):
    limite = time.monotonic() + TIMEOUT_SECONDS
    cmd = ["/usr/bin/wl-paste", "--no-newline", "--type", "text"]
    if primario:
        cmd.append("--primary")
    try:
        padre = os.getpid()
        hijo = subprocess.Popen(
            cmd, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL, start_new_session=True,
            preexec_fn=lambda: limites_hijo(padre))
    except (OSError, subprocess.SubprocessError):
        raise ErrorPortapapeles("Pegar necesita wl-paste (wl-clipboard).") from None
    try:
        datos = bytearray()
        os.set_blocking(hijo.stdout.fileno(), False)
        with selectors.DefaultSelector() as sel:
            sel.register(hijo.stdout, selectors.EVENT_READ)
            while True:
                restante = limite - time.monotonic()
                if restante <= 0 or not sel.select(restante):
                    raise ErrorPortapapeles("Se agotó el tiempo al pegar.")
                trozo = os.read(hijo.stdout.fileno(), min(4096, MAX_BYTES + 1 - len(datos)))
                if not trozo:
                    break
                datos.extend(trozo)
                if len(datos) > MAX_BYTES:
                    raise ErrorPortapapeles("El portapapeles supera 64 KiB.")
        restante = limite - time.monotonic()
        if restante <= 0:
            raise ErrorPortapapeles("Se agotó el tiempo al pegar.")
        try:
            codigo = hijo.wait(timeout=restante)
        except subprocess.TimeoutExpired:
            raise ErrorPortapapeles("Se agotó el tiempo al pegar.") from None
        if codigo != 0:
            raise ErrorPortapapeles("No hay texto en el portapapeles.")
        try:
            return datos.decode("utf-8", errors="strict")
        except UnicodeDecodeError:
            raise ErrorPortapapeles("El portapapeles no es UTF-8 válido.") from None
    finally:
        try:
            os.killpg(hijo.pid, signal.SIGKILL)
        except ProcessLookupError:
            pass
        hijo.stdout.close()
        hijo.wait()


def cancelado(signum, frame):
    signal.signal(signal.SIGTERM, signal.SIG_IGN)
    signal.signal(signal.SIGINT, signal.SIG_IGN)
    raise ErrorPortapapeles("Pegado cancelado.")


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--primary", action="store_true")
    args = ap.parse_args()
    signal.signal(signal.SIGTERM, cancelado)
    signal.signal(signal.SIGINT, cancelado)
    try:
        res = {"ok": True, "text": leer(args.primary)}
    except (ErrorPortapapeles, OSError) as e:
        res = {"ok": False, "error": str(e) if isinstance(e, ErrorPortapapeles)
               else "No se pudo leer el portapapeles."}
    print(json.dumps(res, ensure_ascii=True))
    return 0 if res["ok"] else 1


if __name__ == "__main__":
    sys.exit(main())
