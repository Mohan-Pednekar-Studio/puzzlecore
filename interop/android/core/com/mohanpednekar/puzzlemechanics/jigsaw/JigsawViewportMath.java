package com.mohanpednekar.puzzlemechanics.jigsaw;

/**
 * Pure viewport-fitting and matrix-composition helpers shared by the Android
 * Canvas views and host JVM tests. Maps engine-provided coordinates uniformly
 * into view pixels without duplicating piece cuts, rotation math, or move rules.
 */
public final class JigsawViewportMath {
    private JigsawViewportMath() {}

    /**
     * Uniform scale-and-translate transform mapping an engine rectangle
     * {@code [minX, minX + width] x [minY, minY + height]} centered inside
     * a padded viewport rectangle {@code [padLeft, padLeft + innerW] x [padTop, padTop + innerH]}.
     */
    public static final class FitTransform {
        private final float scale;
        private final float offsetX;
        private final float offsetY;
        private final float left;
        private final float top;
        private final float right;
        private final float bottom;

        public FitTransform(float scale, float offsetX, float offsetY,
                            float left, float top, float right, float bottom) {
            this.scale = scale;
            this.offsetX = offsetX;
            this.offsetY = offsetY;
            this.left = left;
            this.top = top;
            this.right = right;
            this.bottom = bottom;
        }

        public float getScale() { return scale; }
        public float getOffsetX() { return offsetX; }
        public float getOffsetY() { return offsetY; }
        public float getLeft() { return left; }
        public float getTop() { return top; }
        public float getRight() { return right; }
        public float getBottom() { return bottom; }

        public float mapX(float engineX) {
            return scale * engineX + offsetX;
        }

        public float mapY(float engineY) {
            return scale * engineY + offsetY;
        }

        public boolean isEmpty() {
            return scale <= 0f;
        }
    }

    /** Computes a single uniform fit transform for an engine-unit rectangle. */
    public static FitTransform fitRect(float minX, float minY, float engineW, float engineH,
                                       float viewportLeft, float viewportTop,
                                       float viewportWidth, float viewportHeight) {
        if (engineW <= 0f || engineH <= 0f || viewportWidth <= 0f || viewportHeight <= 0f) {
            return new FitTransform(0f, 0f, 0f, viewportLeft, viewportTop, viewportLeft, viewportTop);
        }
        float scale = Math.min(viewportWidth / engineW, viewportHeight / engineH);
        float drawW = engineW * scale;
        float drawH = engineH * scale;
        float left = viewportLeft + (viewportWidth - drawW) * 0.5f;
        float top = viewportTop + (viewportHeight - drawH) * 0.5f;
        float offsetX = left - minX * scale;
        float offsetY = top - minY * scale;
        return new FitTransform(scale, offsetX, offsetY, left, top, left + drawW, top + drawH);
    }

    /** Fits the entire board rectangle {@code [0, pictureWidth] x [0, pictureHeight]}. */
    public static FitTransform fitBoard(PictureJigsawScene scene,
                                        float padLeft, float padTop,
                                        float innerWidth, float innerHeight) {
        return fitRect(0f, 0f,
                scene.getPictureWidth(), scene.getPictureHeight(),
                padLeft, padTop, innerWidth, innerHeight);
    }

    /** Fits a single tray drawing's engine {@code bounds}, preserving protruding tabs. */
    public static FitTransform fitDrawingBounds(PictureJigsawScene.Bounds bounds,
                                                float padLeft, float padTop,
                                                float innerWidth, float innerHeight) {
        return fitRect(bounds.getMinX(), bounds.getMinY(),
                bounds.getWidth(), bounds.getHeight(),
                padLeft, padTop, innerWidth, innerHeight);
    }

    /**
     * Composes the 3x3 row-major matrix values for {@code android.graphics.Matrix.setValues(float[])}
     * that maps full source bitmap pixels {@code [0, bitmapW] x [0, bitmapH]} into
     * engine picture units {@code [0, pictureW] x [0, pictureH]}, applies the engine's
     * verbatim {@code sourceToScene} affine transform, and then applies the uniform
     * {@link FitTransform} to Canvas pixels.
     */
    public static float[] composeImageMatrix(int bitmapWidth,
                                             int bitmapHeight,
                                             int pictureWidth,
                                             int pictureHeight,
                                             PictureJigsawScene.ImageTransform sourceToScene,
                                             FitTransform fit) {
        if (bitmapWidth <= 0 || bitmapHeight <= 0 || pictureWidth <= 0 || pictureHeight <= 0) {
            throw new IllegalArgumentException("Image and picture dimensions must be positive");
        }
        float sx = (float) pictureWidth / (float) bitmapWidth;
        float sy = (float) pictureHeight / (float) bitmapHeight;
        float scale = fit.getScale();
        float a = sourceToScene.getA();
        float b = sourceToScene.getB();
        float c = sourceToScene.getC();
        float d = sourceToScene.getD();
        float tx = sourceToScene.getTx();
        float ty = sourceToScene.getTy();

        return new float[] {
                scale * a * sx, scale * c * sy, scale * tx + fit.getOffsetX(),
                scale * b * sx, scale * d * sy, scale * ty + fit.getOffsetY(),
                0f,             0f,             1f
        };
    }

    /**
     * Hit-tests a view pixel coordinate against the fitted board grid.
     * Returns the row-major cell index, or {@code -1} if outside the board.
     */
    public static int cellAtPoint(FitTransform boardFit, int rows, int columns, float x, float y) {
        if (boardFit.isEmpty() || rows <= 0 || columns <= 0) {
            return -1;
        }
        if (x < boardFit.getLeft() || x >= boardFit.getRight()
                || y < boardFit.getTop() || y >= boardFit.getBottom()) {
            return -1;
        }
        float boardW = boardFit.getRight() - boardFit.getLeft();
        float boardH = boardFit.getBottom() - boardFit.getTop();
        int col = (int) (((x - boardFit.getLeft()) / boardW) * columns);
        int row = (int) (((y - boardFit.getTop()) / boardH) * rows);
        if (col < 0 || col >= columns || row < 0 || row >= rows) {
            return -1;
        }
        return row * columns + col;
    }
}
