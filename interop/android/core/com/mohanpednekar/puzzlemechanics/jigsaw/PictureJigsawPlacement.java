package com.mohanpednekar.puzzlemechanics.jigsaw;

import java.util.Objects;

/**
 * Immutable input-only placement matching {@code PictureJigsawPlacement}.
 * Quarter turns are relative clockwise turns from the piece's initial tray pose.
 */
public final class PictureJigsawPlacement {
    private final int pieceID;
    private final int cell;
    private final int quarterTurns;

    public PictureJigsawPlacement(int pieceID, int cell, int quarterTurns) {
        if (pieceID < 0) {
            throw new IllegalArgumentException("pieceID must be non-negative: " + pieceID);
        }
        if (cell < 0) {
            throw new IllegalArgumentException("cell must be non-negative: " + cell);
        }
        if (quarterTurns < 0 || quarterTurns > 3) {
            throw new IllegalArgumentException("quarterTurns must be in 0..3: " + quarterTurns);
        }
        this.pieceID = pieceID;
        this.cell = cell;
        this.quarterTurns = quarterTurns;
    }

    public int getPieceID() {
        return pieceID;
    }

    public int getCell() {
        return cell;
    }

    public int getQuarterTurns() {
        return quarterTurns;
    }

    @Override
    public boolean equals(Object o) {
        if (this == o) return true;
        if (!(o instanceof PictureJigsawPlacement)) return false;
        PictureJigsawPlacement that = (PictureJigsawPlacement) o;
        return pieceID == that.pieceID
                && cell == that.cell
                && quarterTurns == that.quarterTurns;
    }

    @Override
    public int hashCode() {
        return Objects.hash(pieceID, cell, quarterTurns);
    }

    @Override
    public String toString() {
        return "PictureJigsawPlacement{pieceID=" + pieceID
                + ", cell=" + cell + ", quarterTurns=" + quarterTurns + '}';
    }
}
