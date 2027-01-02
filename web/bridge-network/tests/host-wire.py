import ctypes
import os
import sys

# Actual native C shared library built from the protected engine and ABI.
lib = ctypes.CDLL(os.environ["PUZZLE_MECHANICS_C_LIB"])
handle = lib.bridge_network_wire_v1_handle
handle.argtypes = [ctypes.c_void_p, ctypes.c_uint32, ctypes.c_void_p, ctypes.c_uint32,
                   ctypes.POINTER(ctypes.c_uint32)]
handle.restype = ctypes.c_int32
request = sys.stdin.buffer.read()
payload = ctypes.create_string_buffer(request)
output = ctypes.create_string_buffer(65536)
count = ctypes.c_uint32(0)
status = handle(payload, len(request), output, 65536, ctypes.byref(count))
if status != 0 or not 0 < count.value <= 65536:
    raise RuntimeError(f"Bridge Network C ABI status {status}, count {count.value}")
sys.stdout.buffer.write(output.raw[:count.value])
