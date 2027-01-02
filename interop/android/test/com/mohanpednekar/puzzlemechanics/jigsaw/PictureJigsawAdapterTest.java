package com.mohanpednekar.puzzlemechanics.jigsaw;

import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Collections;
import java.util.LinkedList;
import java.util.List;
import java.util.Map;
import java.util.Queue;
import java.util.concurrent.Executor;

/**
 * Deterministic host JVM tests for the shared Android picture-jigsaw adapter.
 * Uses only JDK 8+ standard library APIs. Native C/JNI execution against the
 * Swift generator is verified separately by the hosted Linux CI probe because
 * this test suite uses a synthetic wire-contract transport double.
 */
public final class PictureJigsawAdapterTest {
    private static final Executor DIRECT = new Executor() {
        @Override
        public void execute(Runnable command) {
            command.run();
        }
    };

    private static int passed = 0;

    private static void check(boolean condition, String message) {
        if (!condition) {
            throw new AssertionError("FAILED: " + message);
        }
        passed++;
    }

    private static void expectThrows(Class<? extends Throwable> expected, Runnable action, String message) {
        try {
            action.run();
        } catch (Throwable t) {
            if (expected.isInstance(t)) {
                passed++;
                return;
            }
            throw new AssertionError("FAILED: " + message + " (got " + t + ")", t);
        }
        throw new AssertionError("FAILED: " + message + " (no exception thrown)");
    }

    private static void assertClose(float actual, float expected, float eps, String message) {
        check(Math.abs(actual - expected) <= eps,
                message + " (expected " + expected + ", got " + actual + ")");
    }

    private static void testJsonStrictness() {
        byte[] valid = ("{\"a\":-145,\"b\":0,\"c\":true,\"d\":false,\"e\":null,"
                + "\"s\":\"ok\\u00b0\\\"\\\\\",\"arr\":[1,-2,{\"x\":3}]}").getBytes(StandardCharsets.UTF_8);
        @SuppressWarnings("unchecked")
        Map<String, Object> obj = (Map<String, Object>) JigsawJson.parse(valid, 65536);
        check(Integer.valueOf(-145).equals(obj.get("a")), "negative int parsed");
        check(Integer.valueOf(0).equals(obj.get("b")), "zero parsed");
        check(Boolean.TRUE.equals(obj.get("c")), "true parsed");
        check(Boolean.FALSE.equals(obj.get("d")), "false parsed");
        check(obj.containsKey("e") && obj.get("e") == null, "null parsed");
        check("ok\u00b0\"\\".equals(obj.get("s")), "escapes decoded");

        String[] invalid = {
                "",
                "   ",
                "{} 1",
                "{\"a\":1,\"a\":2}",
                "{\"a\":1.0}",
                "{\"a\":1e2}",
                "{\"a\":01}",
                "{\"a\":-0}",
                "{\"a\":2147483648}",
                "{\"a\":-2147483649}",
                "{\"a\":+1}",
                "[[[[[[[[[1]]]]]]]]]",
                "{\"a\":}",
                "{\"a\":\"unterminated",
                "{\"a\":\"\\x\"}"
        };
        for (final String bad : invalid) {
            expectThrows(IllegalArgumentException.class, new Runnable() {
                @Override
                public void run() {
                    JigsawJson.parse(bad.getBytes(StandardCharsets.UTF_8), 65536);
                }
            }, "reject invalid JSON: " + bad);
        }

        expectThrows(IllegalArgumentException.class, new Runnable() {
            @Override
            public void run() {
                JigsawJson.parse(new byte[] { (byte) 0xFF, (byte) 0xFE }, 65536);
            }
        }, "reject invalid UTF-8");

        expectThrows(IllegalArgumentException.class, new Runnable() {
            @Override
            public void run() {
                JigsawJson.parse(new byte[65537], 65536);
            }
        }, "reject oversized response");

        expectThrows(IllegalArgumentException.class, new Runnable() {
            @Override
            public void run() {
                JigsawJson.parse(null, 65536);
            }
        }, "reject null response");
    }

    private static void testIdentityCanonicalUInt64() {
        check(new PictureJigsawIdentity(1, "beginner", "0").getSeed().equals("0"), "seed 0 accepted");
        check(new PictureJigsawIdentity(1, "easy", "42").getSeed().equals("42"), "seed 42 accepted");
        check(new PictureJigsawIdentity(1, "easy", "18446744073709551615").getSeed()
                .equals("18446744073709551615"), "UInt64 max accepted without signed long truncation");

        String[] badSeeds = {
                null, "", "00", "01", "-1", "+1", "42 ", " 42", "18446744073709551616", "99999999999999999999", "abc"
        };
        for (final String bad : badSeeds) {
            expectThrows(IllegalArgumentException.class, new Runnable() {
                @Override
                public void run() {
                    new PictureJigsawIdentity(1, "easy", bad);
                }
            }, "reject noncanonical seed: " + bad);
        }
        expectThrows(IllegalArgumentException.class, new Runnable() {
            @Override
            public void run() {
                new PictureJigsawIdentity(0, "easy", "1");
            }
        }, "reject non-positive recipeVersion");
        expectThrows(IllegalArgumentException.class, new Runnable() {
            @Override
            public void run() {
                new PictureJigsawIdentity(1, "", "1");
            }
        }, "reject empty difficulty");
    }

    private static void testNativeTransportIsLazy() {
        JigsawTransport nativeTransport = JigsawTransport.nativeTransport();
        check(nativeTransport != null, "nativeTransport handle created without eager JNI loadLibrary");
    }

    private static void testClientEncodingAndStrictDecoding() {
        final List<String> sent = new ArrayList<String>();
        final Queue<String> replies = new LinkedList<String>();
        JigsawTransport recording = new JigsawTransport() {
            @Override
            public byte[] handle(byte[] request) {
                byte[] copy = request.clone();
                sent.add(new String(copy, StandardCharsets.UTF_8));
                check(Arrays.equals(copy, request), "transport receives intact bytes");
                return replies.remove().getBytes(StandardCharsets.UTF_8);
            }
        };
        final PictureJigsawClient client = new PictureJigsawClient(recording);
        final PictureJigsawIdentity id = new PictureJigsawIdentity(1, "easy", "18446744073709551615");

        replies.add("{\"family\":\"pictureJigsaw\",\"levels\":[{\"allowsRotation\":false,\"columns\":3,"
                + "\"difficulty\":\"beginner\",\"rows\":3},{\"allowsRotation\":true,\"columns\":4,"
                + "\"difficulty\":\"easy\",\"rows\":4}],\"recipeVersion\":1,\"schemaVersion\":1,\"unitsPerCell\":1000}");
        PictureJigsawWireResult<PictureJigsawWireResult.Capabilities> caps = client.capabilities();
        check(caps.isOk(), "capabilities ok");
        check(caps.getValue().getLevels().size() == 2, "two levels");
        check(caps.getValue().getUnitsPerCell() == 1000, "unitsPerCell 1000");
        check(sent.get(0).equals("{\"schemaVersion\":1,\"family\":\"pictureJigsaw\",\"operation\":\"capabilities\"}"),
                "exact capabilities request");

        replies.add("{\"allowsRotation\":true,\"canUndo\":false,\"columns\":4,\"difficulty\":\"easy\","
                + "\"family\":\"pictureJigsaw\",\"pieces\":[],\"placements\":[],\"recipeVersion\":1,"
                + "\"rows\":4,\"schemaVersion\":1,\"seed\":\"18446744073709551615\",\"solved\":false,"
                + "\"unitsPerCell\":1000}");
        PictureJigsawWireResult<PictureJigsawWireResult.BoardState> gen = client.generate(id);
        check(gen.isOk(), "generate ok");
        check(gen.getValue().getIdentity().equals(id), "identity preserved including UInt64 max seed");
        check(sent.get(1).contains("\"operation\":\"generate\""), "generate operation encoded");
        check(!sent.get(1).contains("\"placements\""), "generate omits placements");

        replies.add("{\"error\":\"moveUnavailable\",\"schemaVersion\":1}");
        PictureJigsawWireResult<PictureJigsawWireResult.BoardState> rejected =
                client.place(id, Collections.<PictureJigsawPlacement>emptyList(), new PictureJigsawPlacement(0, 1, 2));
        check(!rejected.isOk() && "moveUnavailable".equals(rejected.getError()), "protocol error returned");
        check(sent.get(2).contains("\"placement\":{\"pieceID\":0,\"cell\":1,\"quarterTurns\":2}"),
                "place payload encoded");

        // Presentation request with non-null selection and negative tab overflow coords.
        replies.add(samplePresentationResponse(id, new PictureJigsawSelection(0, 1), false));
        PictureJigsawWireResult<PictureJigsawScene> sceneRes =
                client.presentation(id, Collections.<PictureJigsawPlacement>emptyList(), new PictureJigsawSelection(0, 1));
        check(sceneRes.isOk(), "presentation ok");
        PictureJigsawScene scene = sceneRes.getValue();
        check(scene.getPictureWidth() == 2000 && scene.getPictureHeight() == 2000, "picture dimensions");
        check(scene.canRotate() && !scene.canUndo() && !scene.isSolved(), "control flags");
        check(scene.getSelection().equals(new PictureJigsawSelection(0, 1)), "selection decoded");
        check(scene.getTray().get(0).getBounds().getMinX() == -145, "negative tab overflow bounds preserved");
        check(scene.getTray().get(0).getSourceToScene().getC() == -1, "negative matrix entry preserved");
        check(scene.getCells().size() == 4 && scene.getCells().get(0) == null, "null occupancy cells decoded");
        check(sent.get(3).contains("\"selection\":{\"pieceID\":0,\"quarterTurns\":1}"), "selection encoded");

        // Presentation with null selection.
        replies.add(samplePresentationResponse(id, null, false));
        check(client.presentation(id, Collections.<PictureJigsawPlacement>emptyList(), null).isOk(),
                "presentation null selection ok");
        check(sent.get(4).contains("\"selection\":null"), "null selection encoded");

        // Mismatched identity fails closed.
        replies.add("{\"allowsRotation\":true,\"canUndo\":false,\"columns\":4,\"difficulty\":\"beginner\","
                + "\"family\":\"pictureJigsaw\",\"pieces\":[],\"placements\":[],\"recipeVersion\":1,"
                + "\"rows\":4,\"schemaVersion\":1,\"seed\":\"42\",\"solved\":false,\"unitsPerCell\":1000}");
        expectThrows(IllegalArgumentException.class, new Runnable() {
            @Override
            public void run() {
                client.generate(id);
            }
        }, "mismatched response identity rejected");

        // Wrong schema version fails closed.
        replies.add("{\"error\":\"invalidRequest\",\"schemaVersion\":2}");
        expectThrows(IllegalArgumentException.class, new Runnable() {
            @Override
            public void run() {
                client.capabilities();
            }
        }, "unsupported response schema rejected");

        // Request exceeding 4096 bytes fails before calling transport.
        final List<PictureJigsawPlacement> hugeHistory = new ArrayList<PictureJigsawPlacement>();
        for (int i = 0; i < 150; i++) {
            hugeHistory.add(new PictureJigsawPlacement(i, i, 0));
        }
        expectThrows(IllegalArgumentException.class, new Runnable() {
            @Override
            public void run() {
                client.open(id, hugeHistory);
            }
        }, "oversized request rejected before transport");

        // Inconsistent scene (cells occupancy disagrees with placed drawings) fails closed.
        replies.add("{\"difficulty\":\"easy\",\"family\":\"pictureJigsaw\",\"presentation\":{"
                + "\"canRotate\":false,\"canUndo\":true,\"cells\":[99,null,null,null],"
                + "\"columns\":2,\"pictureHeight\":2000,\"pictureWidth\":2000,"
                + "\"placed\":[{\"bounds\":{\"maxX\":1000,\"maxY\":1000,\"minX\":0,\"minY\":0},"
                + "\"cell\":0,\"clipOutline\":[{\"x\":0,\"y\":0}],\"pieceID\":0,\"rotation\":0,"
                + "\"screenEdges\":[0,0,0,0],\"sourceToScene\":{\"a\":1,\"b\":0,\"c\":0,\"d\":1,\"tx\":0,\"ty\":0}}],"
                + "\"rows\":2,\"selection\":null,\"solved\":false,\"tray\":[],\"unitsPerCell\":1000},"
                + "\"recipeVersion\":1,\"schemaVersion\":1,\"seed\":\"18446744073709551615\"}");
        expectThrows(IllegalArgumentException.class, new Runnable() {
            @Override
            public void run() {
                client.presentation(id, Collections.<PictureJigsawPlacement>emptyList(), null);
            }
        }, "mismatched cells/placed rejected");

        // Selection referring to a piece not in tray fails closed.
        replies.add("{\"difficulty\":\"easy\",\"family\":\"pictureJigsaw\",\"presentation\":{"
                + "\"canRotate\":true,\"canUndo\":false,\"cells\":[null,null,null,null],"
                + "\"columns\":2,\"pictureHeight\":2000,\"pictureWidth\":2000,"
                + "\"placed\":[],\"rows\":2,\"selection\":{\"pieceID\":9,\"quarterTurns\":0},"
                + "\"solved\":false,\"tray\":[],\"unitsPerCell\":1000},"
                + "\"recipeVersion\":1,\"schemaVersion\":1,\"seed\":\"18446744073709551615\"}");
        expectThrows(IllegalArgumentException.class, new Runnable() {
            @Override
            public void run() {
                client.presentation(id, Collections.<PictureJigsawPlacement>emptyList(), new PictureJigsawSelection(9, 0));
            }
        }, "selection outside tray rejected");
    }

    private static void testViewportMathAndMatrixComposition() {
        // Test uniform board fit inside wide landscape viewport (letterboxed horizontally).
        JigsawViewportMath.FitTransform wideFit = JigsawViewportMath.fitRect(0f, 0f, 4000f, 4000f, 10f, 20f, 800f, 400f);
        assertClose(wideFit.getScale(), 0.1f, 1e-5f, "uniform scale constrained by height");
        assertClose(wideFit.getLeft(), 210f, 1e-4f, "board horizontally centered");
        assertClose(wideFit.getTop(), 20f, 1e-4f, "board top matches pad");
        assertClose(wideFit.getRight(), 610f, 1e-4f, "board width matches height");
        assertClose(wideFit.getBottom(), 420f, 1e-4f, "board bottom matches height");

        // Test row-major hit-testing inside the fitted 4x4 board.
        check(JigsawViewportMath.cellAtPoint(wideFit, 4, 4, 209f, 100f) == -1, "left margin rejected");
        check(JigsawViewportMath.cellAtPoint(wideFit, 4, 4, 610f, 100f) == -1, "right edge rejected");
        check(JigsawViewportMath.cellAtPoint(wideFit, 4, 4, 220f, 30f) == 0, "top-left cell 0");
        check(JigsawViewportMath.cellAtPoint(wideFit, 4, 4, 599f, 30f) == 3, "top-right cell 3");
        check(JigsawViewportMath.cellAtPoint(wideFit, 4, 4, 220f, 410f) == 12, "bottom-left cell 12");
        check(JigsawViewportMath.cellAtPoint(wideFit, 4, 4, 599f, 410f) == 15, "bottom-right cell 15");

        // Test tray bounds fitting with protruding negative tab overflow.
        PictureJigsawScene.Bounds tabBounds = new PictureJigsawScene.Bounds(-145, -115, 1145, 1000);
        JigsawViewportMath.FitTransform trayFit = JigsawViewportMath.fitDrawingBounds(tabBounds, 4f, 4f, 100f, 100f);
        check(trayFit.mapX(-145f) >= 3.99f && trayFit.mapX(1145f) <= 104.01f, "horizontal tabs fit inside tile");
        check(trayFit.mapY(-115f) >= 3.99f && trayFit.mapY(1000f) <= 104.01f, "vertical tabs fit inside tile");

        // Verify composeImageMatrix across all 4 affine rotations and a non-square bitmap.
        int units = 1000;
        int pictureW = 4000;
        int pictureH = 4000;
        int bitmapW = 800;
        int bitmapH = 400;
        int originX = 1000;
        int originY = 2000;
        int[][] mats = {
                { 1, 0, 0, 1, 0, 0 },
                { 0, 1, -1, 0, units, 0 },
                { -1, 0, 0, -1, units, units },
                { 0, -1, 1, 0, 0, units }
        };
        int[][] testOffsets = { { 0, 0 }, { 1000, 0 }, { 500, -115 }, { 1145, 500 }, { 1000, 1000 } };
        for (int rot = 0; rot < 4; rot++) {
            int a = mats[rot][0], b = mats[rot][1], c = mats[rot][2], d = mats[rot][3];
            int ox = mats[rot][4], oy = mats[rot][5];
            int tx = ox - a * originX - c * originY;
            int ty = oy - b * originX - d * originY;
            PictureJigsawScene.ImageTransform transform =
                    new PictureJigsawScene.ImageTransform(a, b, c, d, tx, ty);
            float[] m = JigsawViewportMath.composeImageMatrix(
                    bitmapW, bitmapH, pictureW, pictureH, transform, trayFit);
            check(m.length == 9 && m[6] == 0f && m[7] == 0f && m[8] == 1f, "affine 3x3 row 2");
            for (int[] off : testOffsets) {
                float srcX = originX + off[0];
                float srcY = originY + off[1];
                float bmpU = srcX * ((float) bitmapW / pictureW);
                float bmpV = srcY * ((float) bitmapH / pictureH);
                float canvasX = m[0] * bmpU + m[1] * bmpV + m[2];
                float canvasY = m[3] * bmpU + m[4] * bmpV + m[5];

                float engineX = a * srcX + c * srcY + tx;
                float engineY = b * srcX + d * srcY + ty;
                assertClose(canvasX, trayFit.mapX(engineX), 1e-3f, "matrix X matches clipOutline rot=" + rot);
                assertClose(canvasY, trayFit.mapY(engineY), 1e-3f, "matrix Y matches clipOutline rot=" + rot);
            }
        }
    }

    private static void testControllerLifecycleAndStaleGuard() {
        FakeJigsawTransport fake = new FakeJigsawTransport(true);
        PictureJigsawClient client = new PictureJigsawClient(fake);
        PictureJigsawController controller = new PictureJigsawController(client, DIRECT, DIRECT);

        final List<PictureJigsawScene> scenes = new ArrayList<PictureJigsawScene>();
        final List<List<PictureJigsawPlacement>> saved = new ArrayList<List<PictureJigsawPlacement>>();
        final List<String> rejections = new ArrayList<String>();
        final List<String> errors = new ArrayList<String>();

        controller.setListener(new PictureJigsawController.Listener() {
            @Override
            public void onSceneUpdated(PictureJigsawScene scene, boolean allowsRotation) {
                scenes.add(scene);
            }

            @Override
            public void onDurablePlacementsChanged(PictureJigsawIdentity id,
                                                   List<PictureJigsawPlacement> acceptedPlacements,
                                                   boolean solved) {
                saved.add(acceptedPlacements);
            }

            @Override
            public void onPlacementRejected(String errorCode) {
                rejections.add(errorCode);
            }

            @Override
            public void onError(String message) {
                errors.add(message);
            }
        });

        PictureJigsawIdentity id = new PictureJigsawIdentity(1, "easy", "42");
        controller.generate(id);
        check(errors.isEmpty(), "no errors on generate");
        check(saved.size() == 1 && saved.get(0).isEmpty(), "generate emits empty durable state");
        check(controller.getCurrentScene().getTray().size() == 2, "2 tray pieces");
        check(!controller.getCurrentScene().canRotate(), "rotate disabled before selection");
        check(!controller.getCurrentScene().canUndo(), "undo disabled when empty");

        // Select piece 0 -> ephemeral presentation only, never persisted.
        controller.selectPiece(0);
        check(saved.size() == 1, "selection never triggers persistence");
        check(controller.getSelection().equals(new PictureJigsawSelection(0, 0)), "piece 0 selected");
        check(controller.getCurrentScene().canRotate(), "rotate enabled after selection");

        // Rotate clockwise 0 -> 1 -> 2 -> 3 -> 0.
        controller.rotateSelectedClockwise();
        check(controller.getSelection().equals(new PictureJigsawSelection(0, 1)), "rotated to 1");
        check(controller.getCurrentScene().findTrayDrawing(0).getRotation() == 2, "initial(1)+extra(1)=2");
        check(saved.size() == 1, "rotation never triggers persistence");

        // Wrong placement leaves durable state and selection intact.
        controller.placeSelectedAtCell(1);
        check(rejections.size() == 1 && "moveUnavailable".equals(rejections.get(0)), "wrong cell rejected");
        check(saved.size() == 1, "rejected drop never persists");
        check(controller.getSelection().equals(new PictureJigsawSelection(0, 1)), "selection preserved on rejection");

        // Rotate twice more: 1 -> 2 -> 3 (initial 1 + extra 3 == 0 mod 4 => upright!).
        controller.rotateSelectedClockwise();
        controller.rotateSelectedClockwise();
        check(controller.getSelection().equals(new PictureJigsawSelection(0, 3)), "rotated to 3");
        controller.placeSelectedAtCell(0);
        check(saved.size() == 2 && saved.get(1).size() == 1, "accepted placement persisted");
        check(controller.getSelection() == null, "selection cleared after acceptance");
        check(controller.getCurrentScene().canUndo(), "undo enabled after placement");
        check(controller.getCurrentScene().getTray().size() == 1, "1 piece left in tray");

        // Selecting an already-placed piece is ignored.
        int callCountBefore = fake.callCount;
        controller.selectPiece(0);
        check(fake.callCount == callCountBefore, "placed piece cannot be selected");

        // Unconfirmed restart is strictly a no-op.
        controller.restart(false);
        check(fake.callCount == callCountBefore, "unconfirmed restart sends no request");
        check(controller.getDurablePlacements().size() == 1, "unconfirmed restart keeps placements");

        // Undo reverts to root.
        controller.undo();
        check(saved.size() == 3 && saved.get(2).isEmpty(), "undo persisted empty placements");
        check(!controller.getCurrentScene().canUndo(), "undo disabled at root");

        // Open existing progress does not re-emit persistence callback.
        List<PictureJigsawPlacement> resume = Collections.singletonList(new PictureJigsawPlacement(0, 0, 3));
        controller.open(id, resume);
        check(saved.size() == 3, "open does not emit redundant persistence write");
        check(controller.getDurablePlacements().equals(resume), "open restores durable placements");

        // Confirmed restart resets to empty.
        controller.restart(true);
        check(saved.size() == 4 && saved.get(3).isEmpty(), "confirmed restart clears placements");

        // Solve puzzle and verify terminal state disables undo and selection.
        controller.placePieceAtCell(0, 0, 3);
        controller.placePieceAtCell(1, 1, 0);
        check(controller.getCurrentScene().isSolved(), "puzzle solved");
        check(!controller.getCurrentScene().canUndo(), "undo disabled when solved");
        check(controller.getCurrentScene().getTray().isEmpty(), "tray empty when solved");

        // Beginner mode disables rotation cleanly.
        FakeJigsawTransport beginnerFake = new FakeJigsawTransport(false);
        PictureJigsawController beginnerCtrl =
                new PictureJigsawController(new PictureJigsawClient(beginnerFake), DIRECT, DIRECT);
        beginnerCtrl.generate(new PictureJigsawIdentity(1, "beginner", "7"));
        beginnerCtrl.selectPiece(0);
        check(!beginnerCtrl.getCurrentScene().canRotate(), "beginner disallows rotation");
        int beforeRot = beginnerFake.callCount;
        beginnerCtrl.rotateSelectedClockwise();
        check(beginnerFake.callCount == beforeRot, "rotate no-op when canRotate is false");

        // Stale out-of-order response is discarded.
        final Queue<Runnable> queued = new LinkedList<Runnable>();
        Executor manualWorker = new Executor() {
            @Override
            public void execute(Runnable command) {
                queued.add(command);
            }
        };
        PictureJigsawController asyncCtrl =
                new PictureJigsawController(new PictureJigsawClient(new FakeJigsawTransport(true)), manualWorker, DIRECT);
        final List<PictureJigsawIdentity> seenIdentities = new ArrayList<PictureJigsawIdentity>();
        asyncCtrl.setListener(new PictureJigsawController.Listener() {
            @Override
            public void onSceneUpdated(PictureJigsawScene scene, boolean allowsRotation) {
                seenIdentities.add(asyncCtrl.getIdentity());
            }

            @Override
            public void onDurablePlacementsChanged(PictureJigsawIdentity identity,
                                                   List<PictureJigsawPlacement> acceptedPlacements,
                                                   boolean solved) {}

            @Override
            public void onPlacementRejected(String errorCode) {}

            @Override
            public void onError(String message) {}
        });
        PictureJigsawIdentity id1 = new PictureJigsawIdentity(1, "easy", "1");
        PictureJigsawIdentity id2 = new PictureJigsawIdentity(1, "easy", "2");
        asyncCtrl.generate(id1);
        asyncCtrl.generate(id2);
        Runnable first = queued.remove();
        Runnable second = queued.remove();
        second.run();
        first.run(); // stale response must be ignored
        check(seenIdentities.size() == 1 && seenIdentities.get(0).equals(id2),
                "stale out-of-order response discarded");
    }

    private static void testAccessibleLabels() {
        JigsawLabels.Defaults labels = new JigsawLabels.Defaults();
        check("flat".equals(JigsawLabels.Defaults.describeEdge(0)), "flat edge label");
        check("tab 1".equals(JigsawLabels.Defaults.describeEdge(1)), "tab 1 label");
        check("blank 2".equals(JigsawLabels.Defaults.describeEdge(-2)), "blank 2 label");

        PictureJigsawScene.Drawing drawing = new PictureJigsawScene.Drawing(
                2, null, 1,
                new PictureJigsawScene.ImageTransform(0, 1, -1, 0, 1000, 0),
                Arrays.asList(new PictureJigsawScene.Point(0, 0), new PictureJigsawScene.Point(1000, 0)),
                new PictureJigsawScene.Bounds(0, 0, 1000, 1000),
                Arrays.asList(0, 1, -2, 3));
        String pieceDesc = labels.trayPieceDescription(drawing, true, true);
        check(pieceDesc.contains("Piece 3")
                && pieceDesc.contains("selected")
                && pieceDesc.contains("90 degrees")
                && pieceDesc.contains("top flat")
                && pieceDesc.contains("right tab 1")
                && pieceDesc.contains("bottom blank 2")
                && pieceDesc.contains("left tab 3"),
                "semantic tray piece description: " + pieceDesc);

        String emptyWithSel = labels.emptyCellDescription(1, 2, true);
        check(emptyWithSel.contains("Row 2") && emptyWithSel.contains("column 3") && emptyWithSel.contains("Activate"),
                "empty cell activation description");
        String occupied = labels.occupiedCellDescription(0, 0, 4);
        check(occupied.contains("piece 5 placed"), "occupied cell description");
        check(labels.boardDescription("Landscape", 3, 3, 2, 9, false).contains("2 of 9 pieces placed"),
                "board description");
    }

    private static String samplePresentationResponse(PictureJigsawIdentity id,
                                                     PictureJigsawSelection selection,
                                                     boolean solved) {
        String selJson = selection == null
                ? "null"
                : "{\"pieceID\":" + selection.getPieceID() + ",\"quarterTurns\":" + selection.getQuarterTurns() + "}";
        return "{\"difficulty\":" + JigsawJson.quoteString(id.getDifficulty())
                + ",\"family\":\"pictureJigsaw\",\"presentation\":{"
                + "\"canRotate\":" + (selection != null)
                + ",\"canUndo\":false"
                + ",\"cells\":[null,null,null,null]"
                + ",\"columns\":2"
                + ",\"pictureHeight\":2000"
                + ",\"pictureWidth\":2000"
                + ",\"placed\":[]"
                + ",\"rows\":2"
                + ",\"selection\":" + selJson
                + ",\"solved\":" + solved
                + ",\"tray\":[{\"bounds\":{\"maxX\":1145,\"maxY\":1000,\"minX\":-145,\"minY\":0},"
                + "\"cell\":null,\"clipOutline\":[{\"x\":0,\"y\":0},{\"x\":1000,\"y\":0},{\"x\":1000,\"y\":1000},{\"x\":0,\"y\":1000}],"
                + "\"pieceID\":0,\"rotation\":1,\"screenEdges\":[0,1,-2,0],"
                + "\"sourceToScene\":{\"a\":0,\"b\":1,\"c\":-1,\"d\":0,\"tx\":1000,\"ty\":0}}]"
                + ",\"unitsPerCell\":1000}"
                + ",\"recipeVersion\":1,\"schemaVersion\":1,\"seed\":" + JigsawJson.quoteString(id.getSeed()) + "}";
    }

    /**
     * Synthetic wire-contract double for a 2-piece puzzle (piece 0 -> cell 0,
     * initialQuarterTurns=1 when rotation allowed; piece 1 -> cell 1, initial 0).
     * Tests controller protocol handling only, NOT Swift generator output.
     */
    private static final class FakeJigsawTransport implements JigsawTransport {
        private final boolean allowsRotation;
        int callCount;

        FakeJigsawTransport(boolean allowsRotation) {
            this.allowsRotation = allowsRotation;
        }

        @Override
        public byte[] handle(byte[] request) {
            callCount++;
            @SuppressWarnings("unchecked")
            Map<String, Object> req = (Map<String, Object>) JigsawJson.parse(request, 4096);
            String op = JigsawJson.requireString(req, "operation");
            String diff = JigsawJson.requireString(req, "difficulty");
            String seed = JigsawJson.requireString(req, "seed");
            List<PictureJigsawPlacement> history = new ArrayList<PictureJigsawPlacement>();
            if (req.containsKey("placements")) {
                for (Object item : JigsawJson.requireArray(req, "placements")) {
                    Map<String, Object> p = JigsawJson.asObject(item, "placement");
                    history.add(new PictureJigsawPlacement(
                            JigsawJson.requireInt(p, "pieceID"),
                            JigsawJson.requireInt(p, "cell"),
                            JigsawJson.requireInt(p, "quarterTurns")));
                }
            }
            if ("generate".equals(op) || "restart".equals(op)) {
                history.clear();
            } else if ("undo".equals(op)) {
                if (history.isEmpty() || history.size() == 2) {
                    return errorBytes("moveUnavailable");
                }
                history.remove(history.size() - 1);
            } else if ("place".equals(op)) {
                Map<String, Object> prop = JigsawJson.requireObject(req, "placement");
                int pieceID = JigsawJson.requireInt(prop, "pieceID");
                int cell = JigsawJson.requireInt(prop, "cell");
                int turns = JigsawJson.requireInt(prop, "quarterTurns");
                int init = (pieceID == 0 && allowsRotation) ? 1 : 0;
                boolean duplicate = false;
                for (PictureJigsawPlacement existing : history) {
                    if (existing.getPieceID() == pieceID || existing.getCell() == cell) {
                        duplicate = true;
                    }
                }
                if (history.size() >= 2 || duplicate || pieceID != cell
                        || (!allowsRotation && turns != 0)
                        || ((init + turns) % 4 != 0)) {
                    return errorBytes("moveUnavailable");
                }
                history.add(new PictureJigsawPlacement(pieceID, cell, turns));
            } else if ("presentation".equals(op)) {
                Map<String, Object> selObj = JigsawJson.requireNullableObject(req, "selection");
                PictureJigsawSelection sel = selObj == null ? null : new PictureJigsawSelection(
                        JigsawJson.requireInt(selObj, "pieceID"),
                        JigsawJson.requireInt(selObj, "quarterTurns"));
                return buildSceneResponse(diff, seed, history, sel).getBytes(StandardCharsets.UTF_8);
            }
            return buildBoardResponse(diff, seed, history).getBytes(StandardCharsets.UTF_8);
        }

        private byte[] errorBytes(String code) {
            return ("{\"error\":\"" + code + "\",\"schemaVersion\":1}").getBytes(StandardCharsets.UTF_8);
        }

        private String buildBoardResponse(String diff, String seed, List<PictureJigsawPlacement> history) {
            boolean solved = history.size() == 2;
            boolean canUndo = !history.isEmpty() && !solved;
            StringBuilder p = new StringBuilder("[");
            for (int i = 0; i < history.size(); i++) {
                if (i > 0) p.append(',');
                PictureJigsawPlacement item = history.get(i);
                p.append("{\"cell\":").append(item.getCell())
                        .append(",\"pieceID\":").append(item.getPieceID())
                        .append(",\"quarterTurns\":").append(item.getQuarterTurns()).append('}');
            }
            p.append(']');
            return "{\"allowsRotation\":" + allowsRotation
                    + ",\"canUndo\":" + canUndo
                    + ",\"columns\":2,\"difficulty\":" + JigsawJson.quoteString(diff)
                    + ",\"family\":\"pictureJigsaw\",\"pieces\":[],\"placements\":" + p
                    + ",\"recipeVersion\":1,\"rows\":1,\"schemaVersion\":1,\"seed\":" + JigsawJson.quoteString(seed)
                    + ",\"solved\":" + solved + ",\"unitsPerCell\":1000}";
        }

        private String buildSceneResponse(String diff, String seed,
                                          List<PictureJigsawPlacement> history,
                                          PictureJigsawSelection sel) {
            boolean solved = history.size() == 2;
            boolean canUndo = !history.isEmpty() && !solved;
            Integer[] cells = new Integer[] { null, null };
            StringBuilder placed = new StringBuilder("[");
            for (int i = 0; i < history.size(); i++) {
                PictureJigsawPlacement item = history.get(i);
                cells[item.getCell()] = Integer.valueOf(item.getPieceID());
                if (i > 0) placed.append(',');
                placed.append(drawingJson(item.getPieceID(), Integer.valueOf(item.getCell()), 0));
            }
            placed.append(']');
            StringBuilder tray = new StringBuilder("[");
            int trayCount = 0;
            for (int pid = 0; pid < 2; pid++) {
                boolean isPlaced = false;
                for (PictureJigsawPlacement item : history) {
                    if (item.getPieceID() == pid) {
                        isPlaced = true;
                    }
                }
                if (!isPlaced) {
                    if (trayCount > 0) tray.append(',');
                    int init = (pid == 0 && allowsRotation) ? 1 : 0;
                    int extra = (sel != null && sel.getPieceID() == pid) ? sel.getQuarterTurns() : 0;
                    tray.append(drawingJson(pid, null, (init + extra) % 4));
                    trayCount++;
                }
            }
            tray.append(']');
            String selJson = sel == null ? "null"
                    : "{\"pieceID\":" + sel.getPieceID() + ",\"quarterTurns\":" + sel.getQuarterTurns() + "}";
            return "{\"difficulty\":" + JigsawJson.quoteString(diff)
                    + ",\"family\":\"pictureJigsaw\",\"presentation\":{"
                    + "\"canRotate\":" + (allowsRotation && sel != null)
                    + ",\"canUndo\":" + canUndo
                    + ",\"cells\":[" + cells[0] + "," + cells[1] + "]"
                    + ",\"columns\":2,\"pictureHeight\":1000,\"pictureWidth\":2000"
                    + ",\"placed\":" + placed
                    + ",\"rows\":1,\"selection\":" + selJson
                    + ",\"solved\":" + solved
                    + ",\"tray\":" + tray
                    + ",\"unitsPerCell\":1000}"
                    + ",\"recipeVersion\":1,\"schemaVersion\":1,\"seed\":" + JigsawJson.quoteString(seed) + "}";
        }

        private String drawingJson(int pieceID, Integer cell, int rotation) {
            return "{\"bounds\":{\"maxX\":1000,\"maxY\":1000,\"minX\":0,\"minY\":0},"
                    + "\"cell\":" + (cell == null ? "null" : cell.toString())
                    + ",\"clipOutline\":[{\"x\":0,\"y\":0},{\"x\":1000,\"y\":0},{\"x\":1000,\"y\":1000},{\"x\":0,\"y\":1000}],"
                    + "\"pieceID\":" + pieceID
                    + ",\"rotation\":" + rotation
                    + ",\"screenEdges\":[0,1,0,0]"
                    + ",\"sourceToScene\":{\"a\":1,\"b\":0,\"c\":0,\"d\":1,\"tx\":0,\"ty\":0}}";
        }
    }

    public static void main(String[] args) {
        testJsonStrictness();
        testIdentityCanonicalUInt64();
        testNativeTransportIsLazy();
        testClientEncodingAndStrictDecoding();
        testViewportMathAndMatrixComposition();
        testControllerLifecycleAndStaleGuard();
        testAccessibleLabels();
        System.out.println("PictureJigsawAdapterTest: " + passed + " checks passed.");
    }
}
