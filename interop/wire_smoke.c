#include "puzzle_mechanics_wire.h"
#include <assert.h>
#include <stdio.h>
#include <string.h>

static uint8_t generated[PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES + 1u];
static uint8_t replayed[PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES + 1u];

static int contains(const uint8_t *data, uint32_t length, const char *fragment) {
    size_t n = strlen(fragment);
    if (n > length) return 0;
    for (size_t i = 0; i <= (size_t)length - n; ++i)
        if (memcmp(data + i, fragment, n) == 0) return 1;
    return 0;
}

static uint32_t call(const char *request, uint8_t *output) {
    uint32_t length = 0;
    memset(output, 0xA5, PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES + 1u);
    assert(puzzle_wire_v1_handle((const uint8_t *)request, (uint32_t)strlen(request),
        output, PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES, &length) == PUZZLE_WIRE_V1_OK);
    assert(length > 0 && length <= PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES);
    assert(output[length] == 0xA5u); /* no extra write, even at capacity */
    return length;
}

int main(int argc, char **argv) {
    assert(argc == 1 || argc == 2);
    const char *request =
        "{\"schemaVersion\":1,\"operation\":\"generate\",\"recipe\":\"legacyV1\",\"kind\":\"magicSquare\","
        "\"difficulty\":\"beginner\",\"seed\":\"18446744073709551615\",\"size\":5}";
    const char *replay =
        "{\"schemaVersion\":1,\"operation\":\"replay\",\"recipe\":\"legacyV1\",\"kind\":\"magicSquare\","
        "\"difficulty\":\"beginner\",\"seed\":\"18446744073709551615\",\"size\":5}";
    uint32_t n = call(request, generated), m = call(replay, replayed);
    assert(n == m && memcmp(generated, replayed, n) == 0);
    assert(contains(generated, n, "\"seed\":\"18446744073709551615\""));
    assert(contains(generated, n, "\"givens\":"));
    assert(contains(generated, n, "\"solution\":"));
    assert(contains(generated, n, "\"size\":5"));
    if (argc == 2) {
        FILE *fixture = fopen(argv[1], "wb");
        assert(fixture != NULL);
        assert(fwrite(generated, 1, n, fixture) == n);
        assert(fclose(fixture) == 0);
    }

    uint32_t count = 123;
    uint8_t guarded[] = { 0xAA, 0xBB, 0xCC };
    assert(puzzle_wire_v1_handle((const uint8_t *)request, (uint32_t)strlen(request),
        guarded + 1, 1, &count) == PUZZLE_WIRE_V1_INSUFFICIENT_CAPACITY);
    assert(count == n && guarded[0] == 0xAA && guarded[1] == 0xBB && guarded[2] == 0xCC);
    assert(puzzle_wire_v1_handle((const uint8_t *)request, (uint32_t)strlen(request),
        NULL, 0, &count) == PUZZLE_WIRE_V1_INSUFFICIENT_CAPACITY);
    assert(count == n);

    assert(puzzle_wire_v1_handle(NULL, 1, guarded, 1, &count) == PUZZLE_WIRE_V1_INVALID_ARGUMENTS);
    assert(count == 0 && guarded[0] == 0xAA);
    assert(puzzle_wire_v1_handle(NULL, 0, NULL, 1, &count) == PUZZLE_WIRE_V1_INVALID_ARGUMENTS);
    assert(count == 0);
    assert(puzzle_wire_v1_handle(NULL, 0, guarded, 1, NULL) == PUZZLE_WIRE_V1_INVALID_ARGUMENTS);
    assert(guarded[0] == 0xAA);
    assert(puzzle_wire_v1_handle(NULL, UINT32_MAX, replayed, PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES,
        &count) == PUZZLE_WIRE_V1_OK);
    assert(contains(replayed, count, "\"error\":\"requestTooLarge\""));
    assert(!contains(replayed, count, "\"board\":"));
    assert(puzzle_wire_v1_handle(NULL, 0, replayed, PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES,
        &count) == PUZZLE_WIRE_V1_OK);
    assert(contains(replayed, count, "\"error\":\"invalidRequest\""));
    puts("C ABI smoke: deterministic round-trip, exact unsigned seed, capacity and pointer contracts passed");
    return 0;
}
