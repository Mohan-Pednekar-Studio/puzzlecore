package com.mohanpednekar.puzzlemechanics;

import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Paths;
import java.util.Arrays;

public final class NativePracticeSmoke {
    private static final byte[] HUNT =
        ("{\"schemaVersion\":1,\"operation\":\"generate\",\"family\":\"huntGraph\",\"recipeVersion\":1,"
          + "\"difficulty\":\"beginner\",\"seed\":\"18446744073709551615\"}").getBytes(StandardCharsets.UTF_8);

    private static void check(boolean valid,String description) {
        if(!valid) throw new AssertionError(description);
    }
    private static String json(byte[] data) {
        check(data!=null && data.length>0 && data.length<=65536,"bounded response");
        return new String(data,StandardCharsets.UTF_8);
    }
    public static void main(String[] args) throws Exception {
        check(args.length==1,"C fixture path");
        byte[] input=HUNT.clone();
        byte[] given=PuzzleMechanicsNative.handlePractice(input);
        check(Arrays.equals(given,Files.readAllBytes(Paths.get(args[0]))),"direct C byte parity");
        check(Arrays.equals(input,HUNT),"unchanged input");
        check(json(given).contains("\"seed\":\"18446744073709551615\""),"exact UInt64");
        check(json(given).contains("\"hunt\":"),"actual practice payload");
        byte[] other=PuzzleMechanicsNative.handlePractice(input);
        other[0]^=1;
        check(Arrays.equals(given,PuzzleMechanicsNative.handlePractice(input)),"independent response ownership");
        check(json(PuzzleMechanicsNative.handle(input)).contains("\"error\":\"invalidRequest\""),"legacy schema unchanged");
        check(json(PuzzleMechanicsNative.handlePractice(new byte[4097])).contains("\"error\":\"requestTooLarge\""),"bounded oversized input");
        try {
            PuzzleMechanicsNative.handlePractice(null);
            throw new AssertionError("null accepted");
        } catch (NullPointerException expected) {}
        System.out.println("Practice JNI smoke: direct C byte parity, independent buffer, legacy separation and bounded errors passed.");
    }
}
