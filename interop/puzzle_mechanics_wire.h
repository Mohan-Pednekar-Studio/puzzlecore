#ifndef PUZZLE_MECHANICS_WIRE_H
#define PUZZLE_MECHANICS_WIRE_H

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

#define PUZZLE_WIRE_V1_MAX_REQUEST_BYTES 4096u
#define PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES 65536u
#define CLUE_LOOP_FENCE_WIRE_V1_MAX_REQUEST_BYTES 32768u
#define BRIDGE_NETWORK_WIRE_V1_MAX_REQUEST_BYTES 32768u

enum puzzle_wire_v1_status {
    PUZZLE_WIRE_V1_OK = 0,
    PUZZLE_WIRE_V1_INVALID_ARGUMENTS = 1,
    PUZZLE_WIRE_V1_INSUFFICIENT_CAPACITY = 2,
    PUZZLE_WIRE_V1_RESPONSE_TOO_LARGE = 3
};

/*
 * Synchronous UTF-8 JSON in/out. Run generation off the UI thread.
 * The caller owns all three memory regions, which must be valid and disjoint
 * for the duration of the call. Request may be null only when empty or over
 * the request limit (oversized data is not read). Response may be null only
 * with capacity zero. response_bytes must be non-null and suitably aligned.
 *
 * OK: response_bytes bytes were written, with no NUL terminator. Protocol
 * errors are normal JSON responses with OK (not ABI errors).
 * INSUFFICIENT_CAPACITY: response_bytes is the required length, output
 * untouched. Use MAX_RESPONSE_BYTES to avoid generating twice.
 * INVALID_ARGUMENTS/RESPONSE_TOO_LARGE: count is zero if supplied, no output.
 * No native object, mutable handle or allocation crosses this boundary.
 */
int32_t puzzle_wire_v1_handle(const uint8_t *request,
                              uint32_t request_bytes,
                              uint8_t *response,
                              uint32_t response_capacity,
                              uint32_t *response_bytes);

/* Distinct local-practice schema using the identical bounded buffer contract.
 * Existing puzzle_wire_v1_handle remains unchanged. */
int32_t practice_wire_v1_handle(const uint8_t *request,
                                uint32_t request_bytes,
                                uint8_t *response,
                                uint32_t response_capacity,
                                uint32_t *response_bytes);

/* Additional numeric/tactical practice schema v2, same 4096-byte request
 * and 65536-byte response bounds, status values and ownership contract.
 * Both existing v1 symbols and the separate v1 schema remain intact. */
int32_t practice_wire_v2_handle(const uint8_t *request,
                                uint32_t request_bytes,
                                uint8_t *response,
                                uint32_t response_capacity,
                                uint32_t *response_bytes);

/* Separate local-only Check schema, same bounded buffers/status ownership.
 * It is not an authoritative receipt, user confirmation, or record CAS. */
int32_t practice_check_v1_handle(const uint8_t *request,
                                 uint32_t request_bytes,
                                 uint8_t *response,
                                 uint32_t response_capacity,
                                 uint32_t *response_bytes);

/* Separate local picture-piece practice, same caller-owned bounded buffers.
 * The existing wire schemas/capability inventory are not changed. */
int32_t picture_jigsaw_wire_v1_handle(const uint8_t *request,
                                       uint32_t request_bytes,
                                       uint8_t *response,
                                       uint32_t response_capacity,
                                       uint32_t *response_bytes);

/* Dedicated local clue-loop history transport. This symbol uses its
 * separate 32768-byte request bound. Same ownership/status/response limit. */
int32_t clue_loop_fence_wire_v1_handle(const uint8_t *request,
                                      uint32_t request_bytes,
                                      uint8_t *response,
                                      uint32_t response_capacity,
                                      uint32_t *response_bytes);

/* Dedicated local bridge-network input history. Separate 32768-byte
 * request bound. Existing caller-owned buffers/status/response bound. */
int32_t bridge_network_wire_v1_handle(const uint8_t *request,
                                      uint32_t request_bytes,
                                      uint8_t *response,
                                      uint32_t response_capacity,
                                      uint32_t *response_bytes);

/* Request-free catalog. Same caller-owned response contract and status
 * values, 65536-byte bound, deterministic schema-1 metadata only.
 * Does not admit a product, platform, puzzle, or player action. */
int32_t practice_capabilities_v1_read(uint8_t *response,
                                      uint32_t response_capacity,
                                      uint32_t *response_bytes);

#ifdef __cplusplus
}
#endif

#endif
