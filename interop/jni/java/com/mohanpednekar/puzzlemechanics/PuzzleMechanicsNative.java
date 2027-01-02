package com.mohanpednekar.puzzlemechanics;

/**
 * Optional, neutral version-1 mechanics transport for Java and Kotlin consumers.
 * All bytes are caller-owned UTF-8 JSON; no native object or borrowed memory is
 * returned. Do generation on a bounded background executor, not the UI thread.
 * This is local puzzle mechanics, never an authoritative competitive service.
 */
public final class PuzzleMechanicsNative {
    static {
        System.loadLibrary("puzzle_mechanics_jni");
    }

    private PuzzleMechanicsNative() {}

    /** Returns the exact response bytes; protocol errors remain JSON responses. */
    public static native byte[] handle(byte[] request);

    /** Local practice schema, independent of the legacy board contract. */
    public static native byte[] handlePractice(byte[] request);

    /** Additional input-only practice schema v2; original v1 is unchanged. */
    public static native byte[] handlePracticeV2(byte[] request);

    /** Local-only explicit Check; existing practice schemas are unchanged. */
    public static native byte[] handlePracticeCheckV1(byte[] request);

    /** Independent picture-piece practice, not a product admission or score. */
    public static native byte[] handlePictureJigsawV1(byte[] request);

    /** Dedicated clue-loop local practice; independent 32768-byte request. */
    public static native byte[] handleClueLoopFenceV1(byte[] request);

    /** Dedicated bridge-network local practice; independent 32768-byte request. */
    public static native byte[] handleBridgeNetworkV1(byte[] request);

    /** Request-free, neutral capability metadata; no board, answer, or player data. */
    public static native byte[] readPracticeCapabilitiesV1();
}
