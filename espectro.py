"""Espectro de la salida de mpv. No escribe audio en disco."""
import os
os.environ["OPENBLAS_NUM_THREADS"] = "1"
import ctypes
import json
import select
import signal
import subprocess
import sys
import time
import numpy as np

N = 1024
RATE = 24000
BLOQUE = N * 4
WINDOW = np.hanning(N)
EDGES = np.unique(np.rint(np.geomspace(2, 480, 51)).astype(int))
BINS = np.rint(np.geomspace(2, 480, 14)).astype(int)
PACTL = "/usr/bin/pactl"
PAREC = "/usr/bin/parec"
ultimo_aviso = 0.0


def aviso(texto):
    global ultimo_aviso
    ahora = time.monotonic()
    if ahora - ultimo_aviso >= 10:
        print(texto, file=sys.stderr, flush=True)
        ultimo_aviso = ahora


def spectrum(data, edges):
    peaks = np.maximum.reduceat(data[:edges[-1]], edges[:-1])
    db = 20 * np.log10(peaks + 1e-8)
    return np.clip((db + 66) / 56, 0, 1).round(3).tolist()


def analyze(block):
    samples = np.frombuffer(block, dtype="<i2").reshape(N, 2)
    fft = np.abs(np.fft.rfft(samples * WINDOW[:, None], axis=0))
    levels = fft.max(axis=1) / (32768 * WINDOW.sum() / 2)
    return [spectrum(levels, BINS), spectrum(levels, EDGES)]


def pactl_json(*args):
    try:
        salida = subprocess.check_output(
            [PACTL, "-f", "json", "list", *args], timeout=3,
            preexec_fn=morir_con_padre)
        return json.loads(salida)
    except (OSError, subprocess.SubprocessError, ValueError) as e:
        aviso("pactl %s: %s" % (args[0], e))
        return None


def monitor(pid):
    streams = pactl_json("sink-inputs")
    if not isinstance(streams, list):
        return None
    streams = [s for s in streams if isinstance(s, dict)]
    for stream in streams:
        props = stream.get("properties")
        if not isinstance(props, dict):
            props = {}
        if str(props.get("application.process.id", "")) == pid:
            return str(stream.get("index")), str(stream.get("sink"))
    # En PipeWire el sink-input no siempre trae application.process.id;
    # su campo "client" remite al índice de pactl list clients, donde sí está.
    clientes = pactl_json("clients")
    if not isinstance(clientes, list):
        return None
    por_indice = {str(c.get("index")): c for c in clientes if isinstance(c, dict)}
    for stream in streams:
        cli = por_indice.get(str(stream.get("client")))
        if not cli:
            continue
        props = cli.get("properties")
        if not isinstance(props, dict):
            props = {}
        if str(props.get("application.process.id", "")) == pid:
            return str(stream.get("index")), str(stream.get("sink"))
    return None


def monitor_source(sink):
    sinks = pactl_json("sinks")
    if not isinstance(sinks, list):
        return None
    for s in sinks:
        if isinstance(s, dict) and str(s.get("index")) == sink:
            return s.get("monitor_source")
    return None


def morir_con_padre():
    # Si QML mata a este Python con SIGKILL, parec no debe quedar huérfano.
    try:
        ctypes.CDLL("libc.so.6").prctl(1, signal.SIGTERM)
    except Exception:
        pass
    # Cubre la ventana entre fork y prctl: si el padre ya murió, salir.
    try:
        if os.getppid() == 1:
            os._exit(1)
    except Exception:
        pass


def cerrar(proc):
    if proc is None:
        return
    try:
        proc.terminate()
    except Exception:
        pass
    try:
        proc.wait(timeout=1)
    except Exception:
        try:
            proc.kill()
        except Exception:
            pass
        try:
            proc.wait(timeout=1)
        except Exception:
            pass
    try:
        proc.stdout.close()
    except Exception:
        pass


def run(pid):
    espera = 0.3
    while True:
        target = monitor(pid)
        if not target:
            time.sleep(1)
            continue
        index, sink = target
        source = monitor_source(sink)
        if source is None:
            time.sleep(1)
            continue
        # Monitor del sink (nunca el micrófono). La opción --monitor-stream
        # no entrega datos con el stream en pausa/corked en PipeWire.
        cmd = [PAREC, "--raw", "--format=s16le", "--rate=24000",
               "--channels=2", "--latency-msec=40", "--process-time-msec=20",
               "--device=" + str(source)]
        proc = None
        recibio = False
        try:
            proc = subprocess.Popen(
                cmd, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                preexec_fn=morir_con_padre)
            fd = proc.stdout.fileno()
            buf = bytearray()
            siguiente = time.monotonic() + 4
            while True:
                ahora = time.monotonic()
                espera_sel = max(0.0, min(0.5, siguiente - ahora))
                listo, _, _ = select.select([fd], [], [], espera_sel)
                if listo:
                    datos = os.read(fd, BLOQUE * 4)
                    if not datos:
                        break
                    buf.extend(datos)
                    while len(buf) >= BLOQUE:
                        bloque = bytes(buf[:BLOQUE])
                        del buf[:BLOQUE]
                        print(json.dumps(analyze(bloque)), flush=True)
                        recibio = True
                if time.monotonic() >= siguiente:
                    actual = monitor(pid)
                    if actual is None or actual[1] != sink:
                        break
                    index, sink = actual
                    target = actual
                    siguiente = time.monotonic() + 4
        except Exception as e:
            aviso("espectro: %s" % e)
        finally:
            cerrar(proc)
        if recibio:
            espera = 0.3
        else:
            espera = min(5.0, espera * 2)
        time.sleep(espera)


if __name__ == "__main__":
    # Salida inmediata: parec muere con PDEATHSIG y no se queda huérfano.
    signal.signal(signal.SIGTERM, lambda *_: os._exit(0))
    if len(sys.argv) != 2:
        print("Uso: espectro.py <pid_mpv>", file=sys.stderr)
        sys.exit(2)
    run(sys.argv[1])
