package com.mohanpednekar.puzzlemechanics.jigsaw;

/** Pure focus bookkeeping for the native virtual-cell accessibility provider.
 * Cells are zero-based; -1 represents no virtual cell. Native code owns events
 * and determines whether a cell intersects the actually visible view bounds.
 */
public final class JigsawVirtualFocus {
    public static final int NONE = -1;
    private int accessibility = NONE;
    private int hover = NONE;

    public int accessibilityCell() { return accessibility; }
    public int hoverCell() { return hover; }
    public boolean requestAccessibility(int cell, boolean visible) {
        if (cell < 0 || !visible || accessibility == cell) return false;
        accessibility = cell;
        return true;
    }
    public boolean clearAccessibility(int cell) {
        if (cell < 0 || accessibility != cell) return false;
        accessibility = NONE;
        return true;
    }
    public boolean setHover(int cell) {
        if (cell < NONE || hover == cell) return false;
        hover = cell;
        return true;
    }
}
