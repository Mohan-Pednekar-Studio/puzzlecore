"""Testing only: call the real shared Swift wire through the existing C ABI."""
import ctypes
import os
import sys

lib = ctypes.CDLL(os.environ["PUZZLECORE_HOST_LIBRARY"])
wire = lib.picture_jigsaw_wire_v1_handle
wire.argtypes = [
    ctypes.c_void_p, ctypes.c_uint32, ctypes.c_void_p, ctypes.c_uint32,
    ctypes.POINTER(ctypes.c_uint32),
]
wire.restype = ctypes.c_int32
for raw in sys.stdin.buffer:
    request = raw.rstrip(b"\n")
    data = ctypes.create_string_buffer(request)
    out = ctypes.create_string_buffer(65536)
    size = ctypes.c_uint32()
    if wire(data, len(request), out, len(out), ctypes.byref(size)) != 0:
        raise RuntimeError("Real Swift wire ABI rejected test transport")
    sys.stdout.buffer.write(out.raw[:size.value] + b"\n")
    sys.stdout.buffer.flush()
