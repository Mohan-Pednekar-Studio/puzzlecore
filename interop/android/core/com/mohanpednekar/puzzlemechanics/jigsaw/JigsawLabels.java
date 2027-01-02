package com.mohanpednekar.puzzlemechanics.jigsaw;

import java.util.List;

/**
 * Injectable neutral labels and accessible descriptions for the shared jigsaw UI.
 * Consumers supply localized strings for their own product without modifying this adapter.
 */
public interface JigsawLabels {
    String rotateButton();
    String undoButton();
    String restartButton();
    String boardDescription(String pictureDescription, int rows, int columns, int placedCount, int totalCount, boolean solved);
    String emptyCellDescription(int row, int column, boolean hasSelection);
    String occupiedCellDescription(int row, int column, int pieceID);
    String trayPieceDescription(PictureJigsawScene.Drawing drawing, boolean selected, boolean canRotate);
    String statusIdle(int placedCount, int totalCount);
    String statusSelected(int pieceID, int quarterTurns, boolean canRotate);
    String statusPlacementRejected(String errorCode);
    default String statusError() { return "Puzzle unavailable; progress unchanged"; }
    String statusSolved(int totalCount);

    /** Neutral English defaults suitable for host tests and unbranded prototypes. */
    final class Defaults implements JigsawLabels {
        private static final String[] SIDE_NAMES = { "top", "right", "bottom", "left" };

        @Override
        public String rotateButton() {
            return "Rotate";
        }

        @Override
        public String undoButton() {
            return "Undo";
        }

        @Override
        public String restartButton() {
            return "Restart";
        }

        @Override
        public String boardDescription(String pictureDescription, int rows, int columns,
                                       int placedCount, int totalCount, boolean solved) {
            String picture = (pictureDescription == null || pictureDescription.isEmpty())
                    ? "Picture jigsaw"
                    : pictureDescription;
            String state = solved
                    ? "complete"
                    : placedCount + " of " + totalCount + " pieces placed";
            return picture + ", " + rows + " by " + columns + " board, " + state;
        }

        @Override
        public String emptyCellDescription(int row, int column, boolean hasSelection) {
            String base = "Row " + (row + 1) + ", column " + (column + 1) + ", empty";
            return hasSelection ? base + ". Activate to place selected piece." : base;
        }

        @Override
        public String occupiedCellDescription(int row, int column, int pieceID) {
            return "Row " + (row + 1) + ", column " + (column + 1) + ", piece " + (pieceID + 1) + " placed";
        }

        @Override
        public String trayPieceDescription(PictureJigsawScene.Drawing drawing, boolean selected, boolean canRotate) {
            StringBuilder sb = new StringBuilder();
            sb.append("Piece ").append(drawing.getPieceID() + 1);
            if (selected) {
                sb.append(", selected");
            }
            if (canRotate) {
                sb.append(", rotated ").append(drawing.getRotation() * 90).append(" degrees");
            }
            List<Integer> edges = drawing.getScreenEdges();
            sb.append(". Edges: ");
            for (int i = 0; i < 4; i++) {
                if (i > 0) {
                    sb.append(", ");
                }
                sb.append(SIDE_NAMES[i]).append(' ').append(describeEdge(edges.get(i).intValue()));
            }
            return sb.toString();
        }

        @Override
        public String statusIdle(int placedCount, int totalCount) {
            return placedCount + " / " + totalCount + " placed";
        }

        @Override
        public String statusSelected(int pieceID, int quarterTurns, boolean canRotate) {
            String base = "Piece " + (pieceID + 1) + " selected";
            if (canRotate && quarterTurns > 0) {
                return base + " (+" + (quarterTurns * 90) + "\u00b0)";
            }
            return base;
        }

        @Override
        public String statusPlacementRejected(String errorCode) {
            return "Piece does not fit there";
        }

        @Override
        public String statusSolved(int totalCount) {
            return "Puzzle complete (" + totalCount + " / " + totalCount + ")";
        }

        public static String describeEdge(int signedProfile) {
            if (signedProfile == 0) {
                return "flat";
            }
            int magnitude = Math.abs(signedProfile);
            return (signedProfile > 0 ? "tab " : "blank ") + magnitude;
        }
    }
}
