"""Independent test harness using the actual neutral C ABI; not game logic."""
import ctypes
import os
import sys

lib = ctypes.CDLL(os.environ["PUZZLECORE_HOST_LIBRARY"])
wire = lib.clue_loop_fence_wire_v1_handle
byte_pointer = ctypes.POINTER(ctypes.c_uint8)
wire.argtypes = [byte_pointer, ctypes.c_uint32, byte_pointer,
                 ctypes.c_uint32, ctypes.POINTER(ctypes.c_uint32)]
wire.restype = ctypes.c_int32
# One controlled request plus its newline. If greater than the bound,
# the ABI rejects by length without reading the input pointer.
raw = sys.stdin.buffer.read(32770)
if raw.endswith(b"\n"):
    raw = raw[:-1]
input_buffer = (ctypes.c_uint8 * len(raw)).from_buffer_copy(raw) if len(raw) <= 32768 else None
output = (ctypes.c_uint8 * 65536)()
count = ctypes.c_uint32()
assert wire(input_buffer, len(raw), output, len(output), ctypes.byref(count)) == 0
assert 0 < count.value <= len(output)
sys.stdout.buffer.write(bytes(output[:count.value]) + b"\n")
