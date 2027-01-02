package com.mohanpednekar.puzzlemechanics.jigsaw;

import com.mohanpednekar.puzzlemechanics.PuzzleMechanicsNative;

/**
 * Minimal byte-array transport matching {@code PuzzleMechanicsNative.handlePictureJigsawV1}.
 * Consumers pass UTF-8 JSON requests and receive independent UTF-8 JSON responses.
 */
public interface JigsawTransport {
    byte[] handle(byte[] request);

    /**
     * Returns a lazy wrapper over the existing neutral JNI bridge. The native
     * library is only loaded when {@link #handle(byte[])} is actually invoked.
     */
    static JigsawTransport nativeTransport() {
        return new JigsawTransport() {
            @Override
            public byte[] handle(byte[] request) {
                return PuzzleMechanicsNative.handlePictureJigsawV1(request);
            }
        };
    }
}
