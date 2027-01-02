#include <jni.h>
#include <stdint.h>
#include <stdlib.h>

#include "../puzzle_mechanics_wire.h"

static jbyteArray throw_java(JNIEnv *env, const char *class_name, const char *message) {
    jclass type = (*env)->FindClass(env, class_name);
    if (type != NULL) {
        (*env)->ThrowNew(env, type, message);
        (*env)->DeleteLocalRef(env, type);
    }
    return NULL;
}

/* A synchronous byte-copying adapter over the versioned, bounded C ABI.
 * No Java arrays are pinned during engine generation. No native handle or
 * allocation escapes the call. It is safe to use independent calls from
 * consumer-owned background workers.
 */
typedef int32_t (*WireHandler)(const uint8_t *, uint32_t, uint8_t *, uint32_t, uint32_t *);

static jbyteArray finish_response(JNIEnv *env, uint8_t *output, uint32_t count, int32_t status) {
    if (status != PUZZLE_WIRE_V1_OK || count == 0 || count > PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES) {
        free(output);
        return throw_java(env, "java/lang/IllegalStateException", "Puzzle wire ABI failure");
    }

    jbyteArray response = (*env)->NewByteArray(env, (jsize)count);
    if (response == NULL) {
        free(output);
        if ((*env)->ExceptionCheck(env)) return NULL;
        return throw_java(env, "java/lang/OutOfMemoryError", "Puzzle wire Java response");
    }
    (*env)->SetByteArrayRegion(env, response, 0, (jsize)count, (const jbyte *)output);
    free(output);
    if ((*env)->ExceptionCheck(env)) return NULL;
    return response;
}

static jbyteArray handle_wire(JNIEnv *env, jbyteArray request, WireHandler handler) {
    if (request == NULL)
        return throw_java(env, "java/lang/NullPointerException", "Puzzle wire request");

    jsize length = (*env)->GetArrayLength(env, request);
    uint8_t request_buffer[PUZZLE_WIRE_V1_MAX_REQUEST_BYTES];
    const uint8_t *input = NULL;
    if (length > 0 && (uint32_t)length <= PUZZLE_WIRE_V1_MAX_REQUEST_BYTES) {
        (*env)->GetByteArrayRegion(env, request, 0, length, (jbyte *)request_buffer);
        if ((*env)->ExceptionCheck(env)) return NULL;
        input = request_buffer;
    }
    /* Oversized arrays are never copied: the C ABI constructs the ordinary
     * requestTooLarge JSON error without dereferencing their pointer. */
    uint8_t *output = malloc(PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES);
    if (output == NULL)
        return throw_java(env, "java/lang/OutOfMemoryError", "Puzzle wire response");

    uint32_t count = 0;
    int32_t status = handler(input, (uint32_t)length, output,
        PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES, &count);
    return finish_response(env, output, count, status);
}

JNIEXPORT jbyteArray JNICALL
Java_com_mohanpednekar_puzzlemechanics_PuzzleMechanicsNative_handle(
    JNIEnv *env, jclass clazz, jbyteArray request) {
    (void)clazz;
    return handle_wire(env, request, puzzle_wire_v1_handle);
}

JNIEXPORT jbyteArray JNICALL
Java_com_mohanpednekar_puzzlemechanics_PuzzleMechanicsNative_handlePractice(
    JNIEnv *env, jclass clazz, jbyteArray request) {
    (void)clazz;
    return handle_wire(env, request, practice_wire_v1_handle);
}

JNIEXPORT jbyteArray JNICALL
Java_com_mohanpednekar_puzzlemechanics_PuzzleMechanicsNative_handlePracticeV2(
    JNIEnv *env, jclass clazz, jbyteArray request) {
    (void)clazz;
    /* V2 has exactly the same buffer/return-size bounds as both v1 wires. */
    return handle_wire(env, request, practice_wire_v2_handle);
}

JNIEXPORT jbyteArray JNICALL
Java_com_mohanpednekar_puzzlemechanics_PuzzleMechanicsNative_handlePracticeCheckV1(
    JNIEnv *env, jclass clazz, jbyteArray request) {
    (void)clazz;
    return handle_wire(env, request, practice_check_v1_handle);
}

JNIEXPORT jbyteArray JNICALL
Java_com_mohanpednekar_puzzlemechanics_PuzzleMechanicsNative_handlePictureJigsawV1(
    JNIEnv *env, jclass clazz, jbyteArray request) {
    (void)clazz;
    return handle_wire(env, request, picture_jigsaw_wire_v1_handle);
}

/* Separate request copier: the old handle_wire retains its 4096-byte
 * buffer and symbols. This dedicated method accepts its 32 KiB bound. */
JNIEXPORT jbyteArray JNICALL
Java_com_mohanpednekar_puzzlemechanics_PuzzleMechanicsNative_handleClueLoopFenceV1(
    JNIEnv *env, jclass clazz, jbyteArray request) {
    (void)clazz;
    if (request == NULL)
        return throw_java(env, "java/lang/NullPointerException", "Clue loop wire request");
    jsize length = (*env)->GetArrayLength(env, request);
    uint8_t *input = NULL;
    if (length > 0 && (uint32_t)length <= CLUE_LOOP_FENCE_WIRE_V1_MAX_REQUEST_BYTES) {
        input = malloc((size_t)length);
        if (input == NULL)
            return throw_java(env, "java/lang/OutOfMemoryError", "Clue loop wire request");
        (*env)->GetByteArrayRegion(env, request, 0, length, (jbyte *)input);
        if ((*env)->ExceptionCheck(env)) { free(input); return NULL; }
    }
    uint8_t *output = malloc(PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES);
    if (output == NULL) {
        free(input);
        return throw_java(env, "java/lang/OutOfMemoryError", "Clue loop wire response");
    }
    uint32_t count = 0;
    // Oversized requests reach the wire with a null pointer and actual length:
    // the common C ABI produces requestTooLarge without borrowing/reading it.
    int32_t status = clue_loop_fence_wire_v1_handle(input, (uint32_t)length,
        output, PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES, &count);
    free(input);
    return finish_response(env, output, count, status);
}

/* Separate request copier: the old handle_wire retains its 4096-byte
 * buffer and symbols. This dedicated method accepts its 32 KiB bound. */
JNIEXPORT jbyteArray JNICALL
Java_com_mohanpednekar_puzzlemechanics_PuzzleMechanicsNative_handleBridgeNetworkV1(
    JNIEnv *env, jclass clazz, jbyteArray request) {
    (void)clazz;
    if (request == NULL)
        return throw_java(env, "java/lang/NullPointerException", "Bridge network wire request");
    jsize length = (*env)->GetArrayLength(env, request);
    uint8_t *input = NULL;
    if (length > 0 && (uint32_t)length <= BRIDGE_NETWORK_WIRE_V1_MAX_REQUEST_BYTES) {
        input = malloc((size_t)length);
        if (input == NULL)
            return throw_java(env, "java/lang/OutOfMemoryError", "Bridge network wire request");
        (*env)->GetByteArrayRegion(env, request, 0, length, (jbyte *)input);
        if ((*env)->ExceptionCheck(env)) { free(input); return NULL; }
    }
    uint8_t *output = malloc(PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES);
    if (output == NULL) {
        free(input);
        return throw_java(env, "java/lang/OutOfMemoryError", "Bridge network wire response");
    }
    uint32_t count = 0;
    // Oversized requests reach the wire with a null pointer and actual length:
    // the common C ABI produces requestTooLarge without borrowing/reading it.
    int32_t status = bridge_network_wire_v1_handle(input, (uint32_t)length,
        output, PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES, &count);
    free(input);
    return finish_response(env, output, count, status);
}

JNIEXPORT jbyteArray JNICALL
Java_com_mohanpednekar_puzzlemechanics_PuzzleMechanicsNative_readPracticeCapabilitiesV1(
    JNIEnv *env, jclass clazz) {
    (void)clazz;
    uint8_t *output = malloc(PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES);
    if (output == NULL)
        return throw_java(env, "java/lang/OutOfMemoryError", "Puzzle catalog response");
    uint32_t count = 0;
    int32_t status = practice_capabilities_v1_read(output, PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES, &count);
    return finish_response(env, output, count, status);
}
