package com.mohanpednekar.puzzlemechanics.jigsaw.android;

/**
 * Neutral visual tokens injected by a consumer app. Colors are standard ARGB
 * ints; dimensions are dp. No product brand palette is hardcoded in the engine.
 */
public final class JigsawStyle {
    public final int boardBackgroundColor;
    public final int emptyCellColor;
    public final int gridLineColor;
    public final int pieceFallbackColor;
    public final int pieceStrokeColor;
    public final int selectedStrokeColor;
    public final int focusStrokeColor;
    public final int trayTileBackgroundColor;
    public final float strokeWidthDp;
    public final float selectedStrokeWidthDp;
    public final float trayTileSizeDp;
    public final float boardPaddingDp;

    public JigsawStyle(int boardBackgroundColor,
                       int emptyCellColor,
                       int gridLineColor,
                       int pieceFallbackColor,
                       int pieceStrokeColor,
                       int selectedStrokeColor,
                       int focusStrokeColor,
                       int trayTileBackgroundColor,
                       float strokeWidthDp,
                       float selectedStrokeWidthDp,
                       float trayTileSizeDp,
                       float boardPaddingDp) {
        this.boardBackgroundColor = boardBackgroundColor;
        this.emptyCellColor = emptyCellColor;
        this.gridLineColor = gridLineColor;
        this.pieceFallbackColor = pieceFallbackColor;
        this.pieceStrokeColor = pieceStrokeColor;
        this.selectedStrokeColor = selectedStrokeColor;
        this.focusStrokeColor = focusStrokeColor;
        this.trayTileBackgroundColor = trayTileBackgroundColor;
        this.strokeWidthDp = strokeWidthDp;
        this.selectedStrokeWidthDp = selectedStrokeWidthDp;
        this.trayTileSizeDp = trayTileSizeDp;
        this.boardPaddingDp = boardPaddingDp;
    }

    public static JigsawStyle neutralDefaults() {
        return new JigsawStyle(
                0xFFF2F2F2,
                0xFFFFFFFF,
                0xFFC8C8C8,
                0xFFD8D8D8,
                0xFF424242,
                0xFF1565C0,
                0xFF0D47A1,
                0xFFFFFFFF,
                1.5f,
                3.0f,
                76f,
                8f);
    }
}
