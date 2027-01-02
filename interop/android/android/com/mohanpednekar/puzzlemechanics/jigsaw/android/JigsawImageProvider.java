package com.mohanpednekar.puzzlemechanics.jigsaw.android;

import android.graphics.Bitmap;

/**
 * Consumer-supplied picture source for the shared jigsaw Canvas renderer.
 * Neither product's artwork nor resource identifiers live in PuzzleCore.
 */
public interface JigsawImageProvider {
    /**
     * Full assembled image fitted to {@code pictureWidth x pictureHeight}
     * engine units. May return {@code null} while loading; the renderer falls
     * back to a neutral clipped fill without altering piece geometry.
     */
    Bitmap getFullPicture();

    /** Accessible description of the picture for screen readers. */
    String getPictureDescription();
}
