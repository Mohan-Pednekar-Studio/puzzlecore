package com.mohanpednekar.puzzlemechanics.jigsaw;

import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.Map;
import java.util.Objects;

/**
 * Immutable drawing projection decoded verbatim from the engine's authoritative
 * {@code operation="presentation"} response ({@code PictureJigsawPresentation}).
 * Contains zero cut-generation, rotation, or move-legality logic.
 */
public final class PictureJigsawScene {
    public static final class Point {
        private final int x;
        private final int y;

        public Point(int x, int y) {
            this.x = x;
            this.y = y;
        }

        public int getX() {
            return x;
        }

        public int getY() {
            return y;
        }

        @Override
        public boolean equals(Object o) {
            if (this == o) return true;
            if (!(o instanceof Point)) return false;
            Point point = (Point) o;
            return x == point.x && y == point.y;
        }

        @Override
        public int hashCode() {
            return Objects.hash(x, y);
        }
    }

    /**
     * Affine transform matching the engine's SVG/Canvas/CoreGraphics convention:
     * {@code x' = a*x + c*y + tx}, {@code y' = b*x + d*y + ty}.
     * Input coordinates address the full assembled source image.
     */
    public static final class ImageTransform {
        private final int a;
        private final int b;
        private final int c;
        private final int d;
        private final int tx;
        private final int ty;

        public ImageTransform(int a, int b, int c, int d, int tx, int ty) {
            this.a = a;
            this.b = b;
            this.c = c;
            this.d = d;
            this.tx = tx;
            this.ty = ty;
        }

        public int getA() { return a; }
        public int getB() { return b; }
        public int getC() { return c; }
        public int getD() { return d; }
        public int getTx() { return tx; }
        public int getTy() { return ty; }

        @Override
        public boolean equals(Object o) {
            if (this == o) return true;
            if (!(o instanceof ImageTransform)) return false;
            ImageTransform that = (ImageTransform) o;
            return a == that.a && b == that.b && c == that.c
                    && d == that.d && tx == that.tx && ty == that.ty;
        }

        @Override
        public int hashCode() {
            return Objects.hash(a, b, c, d, tx, ty);
        }
    }

    public static final class Bounds {
        private final int minX;
        private final int minY;
        private final int maxX;
        private final int maxY;

        public Bounds(int minX, int minY, int maxX, int maxY) {
            if (maxX < minX || maxY < minY) {
                throw new IllegalArgumentException("Invalid drawing bounds");
            }
            this.minX = minX;
            this.minY = minY;
            this.maxX = maxX;
            this.maxY = maxY;
        }

        public int getMinX() { return minX; }
        public int getMinY() { return minY; }
        public int getMaxX() { return maxX; }
        public int getMaxY() { return maxY; }
        public int getWidth() { return maxX - minX; }
        public int getHeight() { return maxY - minY; }

        @Override
        public boolean equals(Object o) {
            if (this == o) return true;
            if (!(o instanceof Bounds)) return false;
            Bounds bounds = (Bounds) o;
            return minX == bounds.minX && minY == bounds.minY
                    && maxX == bounds.maxX && maxY == bounds.maxY;
        }

        @Override
        public int hashCode() {
            return Objects.hash(minX, minY, maxX, maxY);
        }
    }

    public static final class Drawing {
        private final int pieceID;
        private final Integer cell;
        private final int rotation;
        private final ImageTransform sourceToScene;
        private final List<Point> clipOutline;
        private final Bounds bounds;
        private final List<Integer> screenEdges;

        public Drawing(int pieceID,
                       Integer cell,
                       int rotation,
                       ImageTransform sourceToScene,
                       List<Point> clipOutline,
                       Bounds bounds,
                       List<Integer> screenEdges) {
            if (pieceID < 0) {
                throw new IllegalArgumentException("pieceID must be non-negative: " + pieceID);
            }
            if (rotation < 0 || rotation > 3) {
                throw new IllegalArgumentException("rotation must be in 0..3: " + rotation);
            }
            if (sourceToScene == null) {
                throw new IllegalArgumentException("sourceToScene must be non-null");
            }
            if (clipOutline == null || clipOutline.isEmpty()) {
                throw new IllegalArgumentException("clipOutline must be non-empty");
            }
            if (bounds == null) {
                throw new IllegalArgumentException("bounds must be non-null");
            }
            if (screenEdges == null || screenEdges.size() != 4) {
                throw new IllegalArgumentException("screenEdges must have exactly 4 entries");
            }
            this.pieceID = pieceID;
            this.cell = cell;
            this.rotation = rotation;
            this.sourceToScene = sourceToScene;
            this.clipOutline = Collections.unmodifiableList(new ArrayList<Point>(clipOutline));
            this.bounds = bounds;
            this.screenEdges = Collections.unmodifiableList(new ArrayList<Integer>(screenEdges));
        }

        public int getPieceID() { return pieceID; }
        public Integer getCell() { return cell; }
        public int getRotation() { return rotation; }
        public ImageTransform getSourceToScene() { return sourceToScene; }
        public List<Point> getClipOutline() { return clipOutline; }
        public Bounds getBounds() { return bounds; }
        /** Top, right, bottom, left signed edge profiles facing the player. */
        public List<Integer> getScreenEdges() { return screenEdges; }

        @Override
        public boolean equals(Object o) {
            if (this == o) return true;
            if (!(o instanceof Drawing)) return false;
            Drawing drawing = (Drawing) o;
            return pieceID == drawing.pieceID
                    && rotation == drawing.rotation
                    && Objects.equals(cell, drawing.cell)
                    && sourceToScene.equals(drawing.sourceToScene)
                    && clipOutline.equals(drawing.clipOutline)
                    && bounds.equals(drawing.bounds)
                    && screenEdges.equals(drawing.screenEdges);
        }

        @Override
        public int hashCode() {
            return Objects.hash(pieceID, cell, rotation, sourceToScene, clipOutline, bounds, screenEdges);
        }
    }

    private final int rows;
    private final int columns;
    private final int unitsPerCell;
    private final int pictureWidth;
    private final int pictureHeight;
    private final PictureJigsawSelection selection;
    private final boolean canRotate;
    private final boolean canUndo;
    private final boolean solved;
    private final List<Drawing> tray;
    private final List<Drawing> placed;
    private final List<Integer> cells;

    public PictureJigsawScene(int rows,
                              int columns,
                              int unitsPerCell,
                              int pictureWidth,
                              int pictureHeight,
                              PictureJigsawSelection selection,
                              boolean canRotate,
                              boolean canUndo,
                              boolean solved,
                              List<Drawing> tray,
                              List<Drawing> placed,
                              List<Integer> cells) {
        if (rows <= 0 || columns <= 0 || unitsPerCell <= 0) {
            throw new IllegalArgumentException("Scene dimensions must be positive");
        }
        long expectedWidth = (long) columns * (long) unitsPerCell;
        long expectedHeight = (long) rows * (long) unitsPerCell;
        if (pictureWidth != expectedWidth || pictureHeight != expectedHeight) {
            throw new IllegalArgumentException("picture dimensions do not match grid geometry");
        }
        int cellCount = rows * columns;
        if (cells == null || cells.size() != cellCount) {
            throw new IllegalArgumentException("cells length must equal rows * columns");
        }
        this.rows = rows;
        this.columns = columns;
        this.unitsPerCell = unitsPerCell;
        this.pictureWidth = pictureWidth;
        this.pictureHeight = pictureHeight;
        this.selection = selection;
        this.canRotate = canRotate;
        this.canUndo = canUndo;
        this.solved = solved;
        this.tray = Collections.unmodifiableList(new ArrayList<Drawing>(tray));
        this.placed = Collections.unmodifiableList(new ArrayList<Drawing>(placed));
        this.cells = Collections.unmodifiableList(new ArrayList<Integer>(cells));

        java.util.Set<Integer> placedIDs = new java.util.HashSet<Integer>();
        java.util.Set<Integer> occupiedCells = new java.util.HashSet<Integer>();
        for (Drawing drawing : this.placed) {
            Integer cell = drawing.getCell();
            if (cell == null || cell.intValue() < 0 || cell.intValue() >= cellCount) {
                throw new IllegalArgumentException("Placed drawing cell out of bounds: " + cell);
            }
            if (!placedIDs.add(Integer.valueOf(drawing.getPieceID()))) {
                throw new IllegalArgumentException("Duplicate placed pieceID: " + drawing.getPieceID());
            }
            if (!occupiedCells.add(cell)) {
                throw new IllegalArgumentException("Duplicate placed cell: " + cell);
            }
            Integer cellEntry = this.cells.get(cell.intValue());
            if (cellEntry == null || cellEntry.intValue() != drawing.getPieceID()) {
                throw new IllegalArgumentException("cells occupancy does not match placed drawing at cell " + cell);
            }
        }
        int nonNullCells = 0;
        for (Integer entry : this.cells) {
            if (entry != null) {
                nonNullCells++;
            }
        }
        if (nonNullCells != this.placed.size()) {
            throw new IllegalArgumentException("cells occupancy count does not match placed drawings");
        }
        java.util.Set<Integer> trayIDs = new java.util.HashSet<Integer>();
        for (Drawing drawing : this.tray) {
            if (drawing.getCell() != null) {
                throw new IllegalArgumentException("Tray drawing must have null cell");
            }
            Integer pid = Integer.valueOf(drawing.getPieceID());
            if (placedIDs.contains(pid) || !trayIDs.add(pid)) {
                throw new IllegalArgumentException("Duplicate or conflicting tray pieceID: " + pid);
            }
        }
        if (selection != null && !trayIDs.contains(Integer.valueOf(selection.getPieceID()))) {
            throw new IllegalArgumentException("Selection refers to piece not in tray: " + selection.getPieceID());
        }
    }

    public int getRows() { return rows; }
    public int getColumns() { return columns; }
    public int getUnitsPerCell() { return unitsPerCell; }
    public int getPictureWidth() { return pictureWidth; }
    public int getPictureHeight() { return pictureHeight; }
    public PictureJigsawSelection getSelection() { return selection; }
    public boolean canRotate() { return canRotate; }
    public boolean canUndo() { return canUndo; }
    public boolean isSolved() { return solved; }
    public List<Drawing> getTray() { return tray; }
    public List<Drawing> getPlaced() { return placed; }
    /** Row-major occupancy: null for empty cells, piece ID for placed cells. */
    public List<Integer> getCells() { return cells; }

    public Drawing findTrayDrawing(int pieceID) {
        for (Drawing drawing : tray) {
            if (drawing.getPieceID() == pieceID) {
                return drawing;
            }
        }
        return null;
    }

    static PictureJigsawScene fromJson(Map<String, Object> obj) {
        int rows = JigsawJson.requireInt(obj, "rows");
        int columns = JigsawJson.requireInt(obj, "columns");
        int unitsPerCell = JigsawJson.requireInt(obj, "unitsPerCell");
        int pictureWidth = JigsawJson.requireInt(obj, "pictureWidth");
        int pictureHeight = JigsawJson.requireInt(obj, "pictureHeight");
        // Swift Codable omits nil optional keys (rather than always encoding null).
        Map<String, Object> selObj = obj.containsKey("selection")
                ? JigsawJson.requireNullableObject(obj, "selection") : null;
        PictureJigsawSelection selection = selObj == null ? null : new PictureJigsawSelection(
                JigsawJson.requireInt(selObj, "pieceID"),
                JigsawJson.requireInt(selObj, "quarterTurns"));
        boolean canRotate = JigsawJson.requireBoolean(obj, "canRotate");
        boolean canUndo = JigsawJson.requireBoolean(obj, "canUndo");
        boolean solved = JigsawJson.requireBoolean(obj, "solved");

        List<Drawing> tray = parseDrawings(JigsawJson.requireArray(obj, "tray"), false, rows * columns);
        List<Drawing> placed = parseDrawings(JigsawJson.requireArray(obj, "placed"), true, rows * columns);

        List<Object> rawCells = JigsawJson.requireArray(obj, "cells");
        List<Integer> cells = new ArrayList<Integer>(rawCells.size());
        for (Object item : rawCells) {
            if (item == null) {
                cells.add(null);
            } else if (item instanceof Integer) {
                int pieceID = ((Integer) item).intValue();
                if (pieceID < 0) {
                    throw new IllegalArgumentException("Negative pieceID in cells");
                }
                cells.add((Integer) item);
            } else {
                throw new IllegalArgumentException("Cell entry must be integer or null");
            }
        }
        return new PictureJigsawScene(rows, columns, unitsPerCell, pictureWidth, pictureHeight,
                selection, canRotate, canUndo, solved, tray, placed, cells);
    }

    private static List<Drawing> parseDrawings(List<Object> rawList, boolean expectPlaced, int cellCount) {
        List<Drawing> result = new ArrayList<Drawing>(rawList.size());
        for (Object item : rawList) {
            Map<String, Object> obj = JigsawJson.asObject(item, "drawing");
            int pieceID = JigsawJson.requireInt(obj, "pieceID");
            Integer cell = expectPlaced || obj.containsKey("cell")
                    ? JigsawJson.requireNullableInt(obj, "cell") : null;
            if (expectPlaced) {
                if (cell == null || cell.intValue() < 0 || cell.intValue() >= cellCount) {
                    throw new IllegalArgumentException("Placed drawing has invalid cell: " + cell);
                }
            } else if (cell != null) {
                throw new IllegalArgumentException("Tray drawing must have null cell");
            }
            int rotation = JigsawJson.requireInt(obj, "rotation");

            Map<String, Object> txObj = JigsawJson.requireObject(obj, "sourceToScene");
            ImageTransform transform = new ImageTransform(
                    JigsawJson.requireInt(txObj, "a"),
                    JigsawJson.requireInt(txObj, "b"),
                    JigsawJson.requireInt(txObj, "c"),
                    JigsawJson.requireInt(txObj, "d"),
                    JigsawJson.requireInt(txObj, "tx"),
                    JigsawJson.requireInt(txObj, "ty"));

            List<Object> rawOutline = JigsawJson.requireArray(obj, "clipOutline");
            List<Point> outline = new ArrayList<Point>(rawOutline.size());
            for (Object ptItem : rawOutline) {
                Map<String, Object> ptObj = JigsawJson.asObject(ptItem, "clipOutline point");
                outline.add(new Point(
                        JigsawJson.requireInt(ptObj, "x"),
                        JigsawJson.requireInt(ptObj, "y")));
            }

            Map<String, Object> bObj = JigsawJson.requireObject(obj, "bounds");
            Bounds bounds = new Bounds(
                    JigsawJson.requireInt(bObj, "minX"),
                    JigsawJson.requireInt(bObj, "minY"),
                    JigsawJson.requireInt(bObj, "maxX"),
                    JigsawJson.requireInt(bObj, "maxY"));

            List<Object> rawEdges = JigsawJson.requireArray(obj, "screenEdges");
            if (rawEdges.size() != 4) {
                throw new IllegalArgumentException("screenEdges must have 4 entries");
            }
            List<Integer> edges = new ArrayList<Integer>(4);
            for (Object edgeItem : rawEdges) {
                if (!(edgeItem instanceof Integer)) {
                    throw new IllegalArgumentException("screenEdge must be an integer");
                }
                edges.add((Integer) edgeItem);
            }

            result.add(new Drawing(pieceID, cell, rotation, transform, outline, bounds, edges));
        }
        return result;
    }

    @Override
    public boolean equals(Object o) {
        if (this == o) return true;
        if (!(o instanceof PictureJigsawScene)) return false;
        PictureJigsawScene that = (PictureJigsawScene) o;
        return rows == that.rows
                && columns == that.columns
                && unitsPerCell == that.unitsPerCell
                && pictureWidth == that.pictureWidth
                && pictureHeight == that.pictureHeight
                && canRotate == that.canRotate
                && canUndo == that.canUndo
                && solved == that.solved
                && Objects.equals(selection, that.selection)
                && tray.equals(that.tray)
                && placed.equals(that.placed)
                && cells.equals(that.cells);
    }

    @Override
    public int hashCode() {
        return Objects.hash(rows, columns, unitsPerCell, pictureWidth, pictureHeight,
                selection, canRotate, canUndo, solved, tray, placed, cells);
    }
}
