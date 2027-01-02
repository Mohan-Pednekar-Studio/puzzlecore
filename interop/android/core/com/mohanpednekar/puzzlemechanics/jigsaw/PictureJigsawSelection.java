package com.mohanpednekar.puzzlemechanics.jigsaw;

import java.util.Objects;

/**
 * Ephemeral tray selection matching {@code PictureJigsawSelection}.
 * Quarter turns are relative clockwise turns from the initial tray pose.
 * Selection is presentation-only and is never persisted by this adapter.
 */
public final class PictureJigsawSelection {
    private final int pieceID;
    private final int quarterTurns;

    public PictureJigsawSelection(int pieceID, int quarterTurns) {
        if (pieceID < 0) {
            throw new IllegalArgumentException("pieceID must be non-negative: " + pieceID);
        }
        if (quarterTurns < 0 || quarterTurns > 3) {
            throw new IllegalArgumentException("quarterTurns must be in 0..3: " + quarterTurns);
        }
        this.pieceID = pieceID;
        this.quarterTurns = quarterTurns;
    }

    public int getPieceID() {
        return pieceID;
    }

    public int getQuarterTurns() {
        return quarterTurns;
    }

    @Override
    public boolean equals(Object o) {
        if (this == o) return true;
        if (!(o instanceof PictureJigsawSelection)) return false;
        PictureJigsawSelection that = (PictureJigsawSelection) o;
        return pieceID == that.pieceID && quarterTurns == that.quarterTurns;
    }

    @Override
    public int hashCode() {
        return Objects.hash(pieceID, quarterTurns);
    }

    @Override
    public String toString() {
        return "PictureJigsawSelection{pieceID=" + pieceID
                + ", quarterTurns=" + quarterTurns + '}';
    }
}
