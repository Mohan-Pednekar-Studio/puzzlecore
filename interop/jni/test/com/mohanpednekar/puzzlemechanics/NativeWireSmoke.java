package com.mohanpednekar.puzzlemechanics;

import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Paths;
import java.util.Arrays;
import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.Callable;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;

public final class NativeWireSmoke {
    private static final String SEED = "18446744073709551615";
    private static final String RECIPE =
        "\"recipe\":\"legacyV1\",\"kind\":\"magicSquare\",\"difficulty\":\"beginner\","
        + "\"seed\":\"" + SEED + "\",\"size\":5";

    private static byte[] request(String operation) {
        return ("{\"schemaVersion\":1,\"operation\":\"" + operation + "\"," + RECIPE + "}")
            .getBytes(StandardCharsets.UTF_8);
    }

    private static void check(boolean valid, String explanation) {
        if (!valid) throw new AssertionError(explanation);
    }

    private static String json(byte[] bytes) {
        check(bytes != null && bytes.length > 0 && bytes.length <= 65536, "bounded response");
        for (byte value : bytes) check(value != 0, "no NUL terminator");
        return new String(bytes, StandardCharsets.UTF_8);
    }

    private static void protocolError(byte[] input, String error) {
        String result = json(PuzzleMechanicsNative.handle(input));
        check(result.contains("\"error\":\"" + error + "\""), "expected " + error);
        check(!result.contains("\"board\":"), "error must not contain a board");
    }

    public static void main(String[] args) throws Exception {
        byte[] generation = request("generate");
        byte[] preserved = generation.clone();
        byte[] expected = PuzzleMechanicsNative.handle(generation);
        String payload = json(expected);
        check(args.length == 1, "direct C fixture path required");
        check(Arrays.equals(expected, Files.readAllBytes(Paths.get(args[0]))),
            "JNI response is byte-identical to the direct C consumer");
        check(Arrays.equals(generation, preserved), "input not mutated");
        check(payload.contains("\"seed\":\"" + SEED + "\""), "exact unsigned seed");
        for (String field : new String[] {"givens", "solution", "size"}) {
            check(payload.contains("\"" + field + "\":"), "board includes " + field);
        }
        check(Arrays.equals(expected, PuzzleMechanicsNative.handle(request("replay"))),
            "exact complete replay");

        byte[] separate = PuzzleMechanicsNative.handle(generation);
        separate[0] ^= 1;
        check(Arrays.equals(expected, PuzzleMechanicsNative.handle(generation)),
            "independent response allocation");

        protocolError(new byte[0], "invalidRequest");
        protocolError(new byte[] {(byte)0xc3, 0x28}, "invalidRequest");
        protocolError(new byte[4096], "invalidRequest");
        protocolError(new byte[4097], "requestTooLarge");
        protocolError(new byte[1 << 20], "requestTooLarge");

        try {
            PuzzleMechanicsNative.handle(null);
            throw new AssertionError("null accepted");
        } catch (NullPointerException expectedError) {
            // JNI null is distinct from a legitimate zero-length request.
        }

        ExecutorService workers = Executors.newFixedThreadPool(4);
        try {
            List<Callable<Void>> calls = new ArrayList<>();
            for (int i = 0; i < 32; ++i) {
                calls.add(() -> {
                    check(Arrays.equals(expected, PuzzleMechanicsNative.handle(request("generate"))),
                        "independent concurrent generation");
                    protocolError(new byte[4097], "requestTooLarge");
                    return null;
                });
            }
            for (Future<Void> result : workers.invokeAll(calls)) result.get();
        } finally {
            workers.shutdownNow();
        }
        System.out.println("JNI host smoke: exact seed/replay, owned bytes, malformed input and concurrent calls passed");
    }
}
