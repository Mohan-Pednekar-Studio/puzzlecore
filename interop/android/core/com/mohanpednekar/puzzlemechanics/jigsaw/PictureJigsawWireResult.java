package com.mohanpednekar.puzzlemechanics.jigsaw;

import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.Objects;

/**
 * Typed result returned by {@link PictureJigsawClient} for picture-jigsaw wire v1 calls.
 * Protocol errors are represented directly via {@link #getError()} rather than exceptions.
 */
public final class PictureJigsawWireResult<T> {
    public static final class LevelInfo {
        private final String difficulty;
        private final int rows;
        private final int columns;
        private final boolean allowsRotation;

        public LevelInfo(String difficulty, int rows, int columns, boolean allowsRotation) {
            this.difficulty = difficulty;
            this.rows = rows;
            this.columns = columns;
            this.allowsRotation = allowsRotation;
        }

        public String getDifficulty() { return difficulty; }
        public int getRows() { return rows; }
        public int getColumns() { return columns; }
        public boolean allowsRotation() { return allowsRotation; }
    }

    public static final class Capabilities {
        private final int recipeVersion;
        private final int unitsPerCell;
        private final List<LevelInfo> levels;

        public Capabilities(int recipeVersion, int unitsPerCell, List<LevelInfo> levels) {
            this.recipeVersion = recipeVersion;
            this.unitsPerCell = unitsPerCell;
            this.levels = Collections.unmodifiableList(new ArrayList<LevelInfo>(levels));
        }

        public int getRecipeVersion() { return recipeVersion; }
        public int getUnitsPerCell() { return unitsPerCell; }
        public List<LevelInfo> getLevels() { return levels; }
    }

    /**
     * Authoritative accepted state returned by {@code generate}, {@code open},
     * {@code place}, {@code undo}, and {@code restart}. Only {@code placements}
     * is durable; consumers persist it atomically in their own isolated store.
     */
    public static final class BoardState {
        private final PictureJigsawIdentity identity;
        private final int rows;
        private final int columns;
        private final int unitsPerCell;
        private final boolean allowsRotation;
        private final List<PictureJigsawPlacement> placements;
        private final boolean solved;
        private final boolean canUndo;

        public BoardState(PictureJigsawIdentity identity,
                          int rows,
                          int columns,
                          int unitsPerCell,
                          boolean allowsRotation,
                          List<PictureJigsawPlacement> placements,
                          boolean solved,
                          boolean canUndo) {
            this.identity = identity;
            this.rows = rows;
            this.columns = columns;
            this.unitsPerCell = unitsPerCell;
            this.allowsRotation = allowsRotation;
            this.placements = Collections.unmodifiableList(new ArrayList<PictureJigsawPlacement>(placements));
            this.solved = solved;
            this.canUndo = canUndo;
        }

        public PictureJigsawIdentity getIdentity() { return identity; }
        public int getRows() { return rows; }
        public int getColumns() { return columns; }
        public int getUnitsPerCell() { return unitsPerCell; }
        public boolean allowsRotation() { return allowsRotation; }
        public List<PictureJigsawPlacement> getPlacements() { return placements; }
        public boolean isSolved() { return solved; }
        public boolean canUndo() { return canUndo; }

        @Override
        public boolean equals(Object o) {
            if (this == o) return true;
            if (!(o instanceof BoardState)) return false;
            BoardState that = (BoardState) o;
            return rows == that.rows
                    && columns == that.columns
                    && unitsPerCell == that.unitsPerCell
                    && allowsRotation == that.allowsRotation
                    && solved == that.solved
                    && canUndo == that.canUndo
                    && identity.equals(that.identity)
                    && placements.equals(that.placements);
        }

        @Override
        public int hashCode() {
            return Objects.hash(identity, rows, columns, unitsPerCell, allowsRotation, placements, solved, canUndo);
        }
    }

    private final T value;
    private final String error;

    private PictureJigsawWireResult(T value, String error) {
        this.value = value;
        this.error = error;
    }

    public static <T> PictureJigsawWireResult<T> ok(T value) {
        return new PictureJigsawWireResult<T>(Objects.requireNonNull(value, "value"), null);
    }

    public static <T> PictureJigsawWireResult<T> error(String error) {
        return new PictureJigsawWireResult<T>(null, Objects.requireNonNull(error, "error"));
    }

    public boolean isOk() {
        return error == null;
    }

    public T getValue() {
        return value;
    }

    public String getError() {
        return error;
    }
}
