package com.mohanpednekar.puzzlemechanics.jigsaw;

import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.Objects;

/**
 * Thin synchronous client over {@code pictureJigsaw} wire schema v1.
 * Performs strict bounded request/response encoding and decoding only.
 * Never generates pieces, computes cuts/rotations, or decides move legality.
 */
public final class PictureJigsawClient {
    public static final int SCHEMA_VERSION = 1;
    public static final String FAMILY = "pictureJigsaw";
    public static final int MAX_REQUEST_BYTES = 4096;
    public static final int MAX_RESPONSE_BYTES = 65536;

    private final JigsawTransport transport;

    public PictureJigsawClient(JigsawTransport transport) {
        this.transport = Objects.requireNonNull(transport, "transport");
    }

    public PictureJigsawWireResult<PictureJigsawWireResult.Capabilities> capabilities() {
        String json = "{\"schemaVersion\":1,\"family\":\"pictureJigsaw\",\"operation\":\"capabilities\"}";
        Map<String, Object> root = send(json);
        String err = checkHeaderOrError(root);
        if (err != null) {
            return PictureJigsawWireResult.error(err);
        }
        requireFamily(root);
        int recipeVersion = JigsawJson.requireInt(root, "recipeVersion");
        int unitsPerCell = JigsawJson.requireInt(root, "unitsPerCell");
        List<Object> rawLevels = JigsawJson.requireArray(root, "levels");
        List<PictureJigsawWireResult.LevelInfo> levels = new ArrayList<PictureJigsawWireResult.LevelInfo>(rawLevels.size());
        for (Object item : rawLevels) {
            Map<String, Object> obj = JigsawJson.asObject(item, "level");
            levels.add(new PictureJigsawWireResult.LevelInfo(
                    JigsawJson.requireString(obj, "difficulty"),
                    JigsawJson.requireInt(obj, "rows"),
                    JigsawJson.requireInt(obj, "columns"),
                    JigsawJson.requireBoolean(obj, "allowsRotation")));
        }
        return PictureJigsawWireResult.ok(new PictureJigsawWireResult.Capabilities(
                recipeVersion, unitsPerCell, levels));
    }

    public PictureJigsawWireResult<PictureJigsawWireResult.BoardState> generate(PictureJigsawIdentity identity) {
        Objects.requireNonNull(identity, "identity");
        StringBuilder sb = beginIdentity(identity, "generate");
        sb.append('}');
        return parseBoard(send(sb.toString()), identity);
    }

    public PictureJigsawWireResult<PictureJigsawWireResult.BoardState> open(
            PictureJigsawIdentity identity, List<PictureJigsawPlacement> placements) {
        return sendHistoryBoard(identity, "open", placements);
    }

    public PictureJigsawWireResult<PictureJigsawWireResult.BoardState> undo(
            PictureJigsawIdentity identity, List<PictureJigsawPlacement> placements) {
        return sendHistoryBoard(identity, "undo", placements);
    }

    public PictureJigsawWireResult<PictureJigsawWireResult.BoardState> restart(
            PictureJigsawIdentity identity, List<PictureJigsawPlacement> placements) {
        return sendHistoryBoard(identity, "restart", placements);
    }

    public PictureJigsawWireResult<PictureJigsawWireResult.BoardState> place(
            PictureJigsawIdentity identity,
            List<PictureJigsawPlacement> placements,
            PictureJigsawPlacement proposedPlacement) {
        Objects.requireNonNull(identity, "identity");
        Objects.requireNonNull(placements, "placements");
        Objects.requireNonNull(proposedPlacement, "proposedPlacement");
        StringBuilder sb = beginIdentity(identity, "place");
        sb.append(",\"placements\":");
        appendPlacements(sb, placements);
        sb.append(",\"placement\":");
        appendPlacement(sb, proposedPlacement);
        sb.append('}');
        return parseBoard(send(sb.toString()), identity);
    }

    public PictureJigsawWireResult<PictureJigsawScene> presentation(
            PictureJigsawIdentity identity,
            List<PictureJigsawPlacement> placements,
            PictureJigsawSelection selection) {
        Objects.requireNonNull(identity, "identity");
        Objects.requireNonNull(placements, "placements");
        StringBuilder sb = beginIdentity(identity, "presentation");
        sb.append(",\"placements\":");
        appendPlacements(sb, placements);
        sb.append(",\"selection\":");
        if (selection == null) {
            sb.append("null");
        } else {
            sb.append("{\"pieceID\":").append(selection.getPieceID())
                    .append(",\"quarterTurns\":").append(selection.getQuarterTurns())
                    .append('}');
        }
        sb.append('}');

        Map<String, Object> root = send(sb.toString());
        String err = checkHeaderOrError(root);
        if (err != null) {
            return PictureJigsawWireResult.error(err);
        }
        requireIdentityMatch(root, identity);
        Map<String, Object> sceneObj = JigsawJson.requireObject(root, "presentation");
        PictureJigsawScene scene = PictureJigsawScene.fromJson(sceneObj);
        if (!Objects.equals(scene.getSelection(), selection) || scene.getPlaced().size() != placements.size()) {
            throw new IllegalArgumentException("Projection does not match requested selection or history");
        }
        for (PictureJigsawPlacement placement : placements) {
            if (placement.getCell() < 0 || placement.getCell() >= scene.getCells().size()
                    || !Integer.valueOf(placement.getPieceID()).equals(scene.getCells().get(placement.getCell()))) {
                throw new IllegalArgumentException("Projection does not match accepted placement");
            }
        }
        return PictureJigsawWireResult.ok(scene);
    }

    private PictureJigsawWireResult<PictureJigsawWireResult.BoardState> sendHistoryBoard(
            PictureJigsawIdentity identity,
            String operation,
            List<PictureJigsawPlacement> placements) {
        Objects.requireNonNull(identity, "identity");
        Objects.requireNonNull(placements, "placements");
        StringBuilder sb = beginIdentity(identity, operation);
        sb.append(",\"placements\":");
        appendPlacements(sb, placements);
        sb.append('}');
        return parseBoard(send(sb.toString()), identity);
    }

    private PictureJigsawWireResult<PictureJigsawWireResult.BoardState> parseBoard(
            Map<String, Object> root, PictureJigsawIdentity expectedIdentity) {
        String err = checkHeaderOrError(root);
        if (err != null) {
            return PictureJigsawWireResult.error(err);
        }
        requireIdentityMatch(root, expectedIdentity);
        int rows = JigsawJson.requireInt(root, "rows");
        int columns = JigsawJson.requireInt(root, "columns");
        int unitsPerCell = JigsawJson.requireInt(root, "unitsPerCell");
        if (rows <= 0 || columns <= 0 || unitsPerCell <= 0) {
            throw new IllegalArgumentException("Board dimensions must be positive");
        }
        boolean allowsRotation = JigsawJson.requireBoolean(root, "allowsRotation");
        boolean solved = JigsawJson.requireBoolean(root, "solved");
        boolean canUndo = JigsawJson.requireBoolean(root, "canUndo");
        List<Object> rawPlacements = JigsawJson.requireArray(root, "placements");
        List<PictureJigsawPlacement> placements = new ArrayList<PictureJigsawPlacement>(rawPlacements.size());
        for (Object item : rawPlacements) {
            Map<String, Object> pObj = JigsawJson.asObject(item, "placement");
            placements.add(new PictureJigsawPlacement(
                    JigsawJson.requireInt(pObj, "pieceID"),
                    JigsawJson.requireInt(pObj, "cell"),
                    JigsawJson.requireInt(pObj, "quarterTurns")));
        }
        return PictureJigsawWireResult.ok(new PictureJigsawWireResult.BoardState(
                expectedIdentity, rows, columns, unitsPerCell, allowsRotation, placements, solved, canUndo));
    }

    private Map<String, Object> send(String requestJson) {
        byte[] requestBytes = requestJson.getBytes(StandardCharsets.UTF_8);
        if (requestBytes.length > MAX_REQUEST_BYTES) {
            throw new IllegalArgumentException("Picture jigsaw request exceeds " + MAX_REQUEST_BYTES + " bytes");
        }
        byte[] responseBytes = transport.handle(requestBytes);
        Object parsed = JigsawJson.parse(responseBytes, MAX_RESPONSE_BYTES);
        return JigsawJson.asObject(parsed, "response");
    }

    private static String checkHeaderOrError(Map<String, Object> root) {
        int schema = JigsawJson.requireInt(root, "schemaVersion");
        if (schema != SCHEMA_VERSION) {
            throw new IllegalArgumentException("Unsupported response schemaVersion: " + schema);
        }
        if (root.containsKey("error")) {
            return JigsawJson.requireString(root, "error");
        }
        return null;
    }

    private static void requireFamily(Map<String, Object> root) {
        String family = JigsawJson.requireString(root, "family");
        if (!FAMILY.equals(family)) {
            throw new IllegalArgumentException("Unexpected response family: " + family);
        }
    }

    private static void requireIdentityMatch(Map<String, Object> root, PictureJigsawIdentity expected) {
        requireFamily(root);
        int recipe = JigsawJson.requireInt(root, "recipeVersion");
        String difficulty = JigsawJson.requireString(root, "difficulty");
        String seed = JigsawJson.requireString(root, "seed");
        if (recipe != expected.getRecipeVersion()
                || !expected.getDifficulty().equals(difficulty)
                || !expected.getSeed().equals(seed)) {
            throw new IllegalArgumentException("Response identity does not match request");
        }
    }

    private static StringBuilder beginIdentity(PictureJigsawIdentity identity, String operation) {
        StringBuilder sb = new StringBuilder(160);
        sb.append("{\"schemaVersion\":").append(SCHEMA_VERSION)
                .append(",\"family\":").append(JigsawJson.quoteString(FAMILY))
                .append(",\"operation\":").append(JigsawJson.quoteString(operation))
                .append(",\"recipeVersion\":").append(identity.getRecipeVersion())
                .append(",\"difficulty\":").append(JigsawJson.quoteString(identity.getDifficulty()))
                .append(",\"seed\":").append(JigsawJson.quoteString(identity.getSeed()));
        return sb;
    }

    private static void appendPlacements(StringBuilder sb, List<PictureJigsawPlacement> placements) {
        sb.append('[');
        for (int i = 0; i < placements.size(); i++) {
            if (i > 0) {
                sb.append(',');
            }
            appendPlacement(sb, placements.get(i));
        }
        sb.append(']');
    }

    private static void appendPlacement(StringBuilder sb, PictureJigsawPlacement placement) {
        sb.append("{\"pieceID\":").append(placement.getPieceID())
                .append(",\"cell\":").append(placement.getCell())
                .append(",\"quarterTurns\":").append(placement.getQuarterTurns())
                .append('}');
    }
}
