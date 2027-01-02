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
    private static void checkCageMath(String fixture,String band,String seed,int size) throws Exception {
        String board=json(PuzzleMechanicsNative.handlePracticeV2(("{\"schemaVersion\":2,\"operation\":\"generate\","
            +"\"family\":\"cageMath\",\"recipeVersion\":2,\"difficulty\":\""+band+"\",\"seed\":\""+seed+"\"}").getBytes(StandardCharsets.UTF_8)));
        int start=board.indexOf("\"givens\":[")+"\"givens\":".length(), end=board.indexOf(']',start);
        check(start>0&&end>start,"public givens");
        String initial=board.substring(start,end+1);int blank=initial.indexOf("null");check(blank>=0,"blank");
        String prefix="\"family\":\"cageMath\",\"recipeVersion\":2,\"difficulty\":\""+band+"\",\"seed\":\""+seed+"\","
            +"\"recordIdentity\":\"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa\",\"entries\":";
        String wrongTuple=null;int correct=0,wrong=0;
        for(int digit=1;digit<=size;digit++) {
            String entries=initial.substring(0,blank)+digit+initial.substring(blank+4);
            String tuple=prefix+entries;
            byte[] input=("{\"schemaVersion\":1,\"operation\":\"check\","+tuple+"}").getBytes(StandardCharsets.UTF_8);
            byte[] original=input.clone();
            String response=json(PuzzleMechanicsNative.handlePracticeCheckV1(input));
            check(Arrays.equals(input,original),"Check input unchanged");
            if(response.equals("{\"schemaVersion\":1,\"wrongCount\":0}"))correct++;
            else {
                check(response.equals("{\"schemaVersion\":1,\"wrongCount\":1}"),"count only");
                wrong++;if(wrongTuple==null)wrongTuple=tuple;
            }
        }
        check(correct==1&&wrong==size-1,"true correctness count");
        byte[] req=("{\"schemaVersion\":1,\"operation\":\"check\","+wrongTuple+"}").getBytes(StandardCharsets.UTF_8);
        byte[] result=PuzzleMechanicsNative.handlePracticeCheckV1(req);
        check(Arrays.equals(result,Files.readAllBytes(Paths.get(fixture+".check"))),"exact C Check byte parity");
        result[0]^=1;check(Arrays.equals(PuzzleMechanicsNative.handlePracticeCheckV1(req),Files.readAllBytes(Paths.get(fixture+".check"))),"independent result");
        String remove="{\"schemaVersion\":1,\"operation\":\"removeWrong\","+wrongTuple+",\"preview\":{"+wrongTuple+",\"wrongCount\":1},\"confirmed\":";
        check(json(PuzzleMechanicsNative.handlePracticeCheckV1((remove+"false}").getBytes(StandardCharsets.UTF_8))).contains("\"error\":\"staleOrUnconfirmedPreview\""),"unconfirmed denied");
        byte[] removed=PuzzleMechanicsNative.handlePracticeCheckV1((remove+"true}").getBytes(StandardCharsets.UTF_8));
        check(Arrays.equals(removed,Files.readAllBytes(Paths.get(fixture+".remove"))),"exact C Remove byte parity");
        check(json(removed).equals("{\"entries\":"+initial+",\"schemaVersion\":1}"),"same givens preserved");
        check(json(PuzzleMechanicsNative.handlePracticeCheckV1(new byte[4097])).contains("\"requestTooLarge\""),"Check bounds");
        try { PuzzleMechanicsNative.handlePracticeCheckV1(null);throw new AssertionError("null checked request accepted");}
        catch(NullPointerException expected){}
        check(json(PuzzleMechanicsNative.handlePracticeV2(req)).contains("\"error\""),"existing V2 rejects Check");
        System.out.println("Cage Math true Check JNI: exact C parity, bounded ownership, confirmed removal.");
    }
    private static void checkPictureJigsaw(String fixture) throws Exception {
        String identity="\"schemaVersion\":1,\"family\":\"pictureJigsaw\",\"recipeVersion\":1,\"difficulty\":\"easy\",\"seed\":\"42\"";
        byte[] generate=("{"+identity+",\"operation\":\"generate\"}").getBytes(StandardCharsets.UTF_8);
        byte[] original=generate.clone(), direct=Files.readAllBytes(Paths.get(fixture+".picture-jigsaw"));
        byte[] board=PuzzleMechanicsNative.handlePictureJigsawV1(generate);
        check(Arrays.equals(board,direct) && Arrays.equals(original,generate),"picture jigsaw C/JNI and input ownership");
        String visible=json(board);
        check(visible.contains("\"placements\":[]")&&!visible.contains("\"solution\""),"public image fragment geometry");
        java.util.regex.Matcher piece=java.util.regex.Pattern
            .compile("\\\"id\\\":0,\\\"imageOrigin\\\":\\{\\\"x\\\":([0-9]+),\\\"y\\\":([0-9]+)\\},\\\"initialQuarterTurns\\\":([0-3])")
            .matcher(visible);
        check(piece.find(),"public image crop and tray rotation");
        int x=Integer.parseInt(piece.group(1)),y=Integer.parseInt(piece.group(2)),turn=Integer.parseInt(piece.group(3));
        String placement="{\"pieceID\":0,\"cell\":"+(y/1000*4+x/1000)+",\"quarterTurns\":"+((4-turn)%4)+"}";
        byte[] changed=PuzzleMechanicsNative.handlePictureJigsawV1(("{"+identity+",\"operation\":\"place\",\"placements\":[],\"placement\":"+placement+"}").getBytes(StandardCharsets.UTF_8));
        check(Arrays.equals(changed,Files.readAllBytes(Paths.get(fixture+".picture-jigsaw.place"))),"direct C placement parity");
        check(json(changed).contains("\"canUndo\":true"),"real accepted placement");
        byte[] undone=PuzzleMechanicsNative.handlePictureJigsawV1(("{"+identity+",\"operation\":\"undo\",\"placements\":["+placement+"]}").getBytes(StandardCharsets.UTF_8));
        check(Arrays.equals(board,undone),"exact undo to generated root");
        byte[] scene=PuzzleMechanicsNative.handlePictureJigsawV1(("{"+identity+",\"operation\":\"presentation\",\"placements\":["+placement+"],\"selection\":{\"pieceID\":1,\"quarterTurns\":2}}").getBytes(StandardCharsets.UTF_8));
        check(Arrays.equals(scene,Files.readAllBytes(Paths.get(fixture+".picture-jigsaw.scene"))),"C/JNI exact shared drawing matrix parity");
        check(json(scene).contains("\"sourceToScene\":")&&json(scene).contains("\"clipOutline\":")&&!json(scene).contains("\"error\""),"shared picture drawing projection");
        board[0]^=1;
        check(Arrays.equals(direct,PuzzleMechanicsNative.handlePictureJigsawV1(generate)),"independent response ownership");
        check(json(PuzzleMechanicsNative.handlePictureJigsawV1(new byte[4097])).contains("\"requestTooLarge\""),"bounded request");
        try { PuzzleMechanicsNative.handlePictureJigsawV1(null);throw new AssertionError("null accepted"); }
        catch(NullPointerException expected) {}
        check(json(PuzzleMechanicsNative.handlePracticeV2(generate)).contains("\"error\""),"old practice route remains distinct");
        System.out.println("Picture-piece jigsaw JNI: exact C byte parity, legal placement, undo and bounded ownership.");
    }
    private static void checkClueLoop(String fixture) throws Exception {
        String identity="\"schemaVersion\":1,\"family\":\"clueLoopFence\",\"recipeVersion\":1,\"difficulty\":\"beginner\",\"seed\":\"42\"";
        byte[] generate=("{"+identity+",\"operation\":\"generate\"}").getBytes(StandardCharsets.UTF_8);
        byte[] original=generate.clone(), direct=Files.readAllBytes(Paths.get(fixture+".clue-loop.generate"));
        byte[] board=PuzzleMechanicsNative.handleClueLoopFenceV1(generate);
        check(Arrays.equals(board,direct)&&Arrays.equals(original,generate),"clue-loop C/JNI and input ownership");
        byte[] mark=("{"+identity+",\"operation\":\"mark\",\"history\":[],\"input\":[23,1]}").getBytes(StandardCharsets.UTF_8);
        byte[] changed=PuzzleMechanicsNative.handleClueLoopFenceV1(mark);
        check(Arrays.equals(changed,Files.readAllBytes(Paths.get(fixture+".clue-loop.mark"))),"clue-loop mark C/JNI exact replay bytes");
        byte[] undo=("{"+identity+",\"operation\":\"undo\",\"history\":[[23,1]]}").getBytes(StandardCharsets.UTF_8);
        check(Arrays.equals(board,PuzzleMechanicsNative.handleClueLoopFenceV1(undo)),"clue-loop undo exact root");
        StringBuilder full=new StringBuilder("{"+identity+",\"operation\":\"open\",\"history\":[");
        for(int i=0;i<4096;i++) {
            if(i!=0)full.append(',');
            full.append("[23,").append(i%2==0?1:0).append(']');
        }
        full.append("]}");
        check(full.length()>28000&&full.length()<32768,"actual full input size");
        while(full.length()<32768)full.append(' ');
        byte[] fullBytes=full.toString().getBytes(StandardCharsets.UTF_8), copy=fullBytes.clone();
        byte[] fullResult=PuzzleMechanicsNative.handleClueLoopFenceV1(fullBytes);
        check(Arrays.equals(fullResult,Files.readAllBytes(Paths.get(fixture+".clue-loop.full")))&&Arrays.equals(fullBytes,copy),"full exact C/JNI response and copied input");
        check(json(fullResult).contains("\"editableEdgeIDs\":[]")&&!json(fullResult).contains("\"error\""),"real 4096-action bound");
        fullResult[0]^=1;
        check(Arrays.equals(PuzzleMechanicsNative.handleClueLoopFenceV1(fullBytes),Files.readAllBytes(Paths.get(fixture+".clue-loop.full"))),"independent response ownership");
        check(json(PuzzleMechanicsNative.handleClueLoopFenceV1(new byte[32769])).contains("\"requestTooLarge\""),"dedicated oversized input");
        check(json(PuzzleMechanicsNative.handlePractice(fullBytes)).contains("\"requestTooLarge\""),"old V1 bound");
        check(json(PuzzleMechanicsNative.handlePracticeV2(fullBytes)).contains("\"requestTooLarge\""),"old V2 bound");
        check(json(PuzzleMechanicsNative.handlePracticeCheckV1(fullBytes)).contains("\"requestTooLarge\""),"old Check bound");
        check(json(PuzzleMechanicsNative.handlePictureJigsawV1(fullBytes)).contains("\"requestTooLarge\""),"old jigsaw bound");
        try { PuzzleMechanicsNative.handleClueLoopFenceV1(null); throw new AssertionError("null accepted"); }
        catch(NullPointerException expected) {}
        System.out.println("Clue-loop JNI actual 4096-action 32KiB C byte parity, old bounds and memory ownership.");
    }

    private static byte[] bridgeParity(String fixture,String suffix,byte[] request) throws Exception {
        byte[] copy=request.clone();
        byte[] direct=Files.readAllBytes(Paths.get(fixture+".bridge-network."+suffix));
        byte[] result=PuzzleMechanicsNative.handleBridgeNetworkV1(request);
        check(Arrays.equals(result,direct)&&Arrays.equals(request,copy),"Bridge Network C/JNI exact parity and input ownership: "+suffix);
        return result;
    }
    private static void checkBridgeNetwork(String fixture) throws Exception {
        String[] bands={"beginner","easy"};
        String[] solutions={"[[0,1],[1,2],[2,1],[3,1],[4,1],[6,2],[7,1]]",
                            "[[0,2],[1,1],[2,1],[3,1],[4,1],[5,1],[6,2],[7,1],[9,1]]"};
        String identity="";
        for(int i=0;i<2;i++) {
            identity="\"schemaVersion\":1,\"family\":\"bridgeNetwork\",\"recipeVersion\":1,\"difficulty\":\""+bands[i]+"\",\"seed\":\"42\"";
            byte[] generated=bridgeParity(fixture,bands[i]+".generate",("{"+identity+",\"operation\":\"generate\"}").getBytes(StandardCharsets.UTF_8));
            check(json(generated).contains("\"size\":5")&&!json(generated).contains("\"solution\""),"public Bridge Network projection");
            byte[] moved=bridgeParity(fixture,bands[i]+".set",("{"+identity+",\"operation\":\"setCount\",\"history\":[],\"input\":[0,2]}").getBytes(StandardCharsets.UTF_8));
            check(json(moved).contains("\"history\":[[0,2]]"),"actual accepted bridge multiplicity");
            byte[] undo=("{"+identity+",\"operation\":\"undo\",\"history\":[[0,2]]}").getBytes(StandardCharsets.UTF_8);
            check(Arrays.equals(generated,PuzzleMechanicsNative.handleBridgeNetworkV1(undo)),"Bridge Network exact undo");
            byte[] finished=bridgeParity(fixture,bands[i]+".terminal",("{"+identity+",\"operation\":\"open\",\"history\":"+solutions[i]+"}").getBytes(StandardCharsets.UTF_8));
            check(json(finished).contains("\"solved\":true")&&json(finished).contains("\"islandConflicts\":[]"),"actual seeded terminal board");
            byte[] restart=("{"+identity+",\"operation\":\"restart\",\"history\":"+solutions[i]+"}").getBytes(StandardCharsets.UTF_8);
            check(Arrays.equals(generated,PuzzleMechanicsNative.handleBridgeNetworkV1(restart)),"Bridge Network exact restart");
        }
        byte[] max=bridgeParity(fixture,"max","{\"schemaVersion\":1,\"family\":\"bridgeNetwork\",\"recipeVersion\":1,\"difficulty\":\"easy\",\"seed\":\"18446744073709551615\",\"operation\":\"generate\"}".getBytes(StandardCharsets.UTF_8));
        check(json(max).contains("\"seed\":\"18446744073709551615\"")&&!json(max).contains("\"error\""),"Bridge Network exact UInt64");
        StringBuilder full=new StringBuilder("{"+identity+",\"operation\":\"open\",\"history\":[");
        for(int i=0;i<4096;i++) { if(i!=0)full.append(',');full.append("[0,").append(i%2==0?2:0).append(']'); }
        full.append("]}");
        check(full.length()>24000&&full.length()<32768,"actual full input size");
        while(full.length()<32768)full.append(' ');
        byte[] fullBytes=full.toString().getBytes(StandardCharsets.UTF_8);
        byte[] fullResult=bridgeParity(fixture,"full",fullBytes);
        check(json(fullResult).contains("\"legalCounts\":[[],[],[],[],[],[],[],[],[],[]]")&&!json(fullResult).contains("\"error\""),"real Bridge Network 4096-action bound");
        fullResult[0]^=1;
        check(Arrays.equals(PuzzleMechanicsNative.handleBridgeNetworkV1(fullBytes),Files.readAllBytes(Paths.get(fixture+".bridge-network.full"))),"independent response ownership");
        check(json(bridgeParity(fixture,"oversized",new byte[32769])).contains("\"requestTooLarge\""),"dedicated oversized input");
        check(json(bridgeParity(fixture,"empty",new byte[0])).contains("\"invalidRequest\""),"empty request");
        check(json(PuzzleMechanicsNative.handlePractice(fullBytes)).contains("\"requestTooLarge\""),"old V1 bound");
        check(json(PuzzleMechanicsNative.handlePracticeV2(fullBytes)).contains("\"requestTooLarge\""),"old V2 bound");
        check(json(PuzzleMechanicsNative.handlePracticeCheckV1(fullBytes)).contains("\"requestTooLarge\""),"old Check bound");
        check(json(PuzzleMechanicsNative.handlePictureJigsawV1(fullBytes)).contains("\"requestTooLarge\""),"old jigsaw bound");
        try { PuzzleMechanicsNative.handleBridgeNetworkV1(null); throw new AssertionError("null accepted"); }
        catch(NullPointerException expected) {}
        System.out.println("Bridge Network JNI: both seeded terminal boards and full4096-action32KiB exact C parity, old bounds and ownership.");
    }

    public static void main(String[] args) throws Exception {
        check(args.length==1,"C fixture path");
        checkPictureJigsaw(args[0]);
        checkClueLoop(args[0]);
        checkBridgeNetwork(args[0]);
        byte[] catalog=PuzzleMechanicsNative.readPracticeCapabilitiesV1();
        byte[] directCatalog=Files.readAllBytes(Paths.get(args[0]+".capabilities"));
        check(Arrays.equals(catalog,directCatalog),"capability C/JNI byte parity");
        check(json(catalog).contains("\"families\"")&&!json(catalog).contains("\"solution\":"),"metadata only");
        catalog[0]^=1;
        check(Arrays.equals(PuzzleMechanicsNative.readPracticeCapabilitiesV1(),directCatalog),"independent catalog result ownership");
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
        byte[] v2=("{\"schemaVersion\":2,\"operation\":\"generate\",\"family\":\"magicSquare\",\"recipeVersion\":2,"
            +"\"difficulty\":\"beginner\",\"seed\":\"12345\"}").getBytes(StandardCharsets.UTF_8);
        byte[] original=v2.clone();
        byte[] newBoard=PuzzleMechanicsNative.handlePracticeV2(v2);
        check(Arrays.equals(newBoard,Files.readAllBytes(Paths.get(args[0]+".v2"))),"v2 direct C byte parity");
        check(Arrays.equals(original,v2),"v2 unchanged input");
        check(json(newBoard).contains("\"numeric\":") && !json(newBoard).contains("\"solution\"") &&
              !json(newBoard).contains("\"error\""),"v2 actual answer-free practice");
        byte[] mutable=PuzzleMechanicsNative.handlePracticeV2(v2);
        mutable[0]^=1;
        check(Arrays.equals(newBoard,PuzzleMechanicsNative.handlePracticeV2(v2)),"v2 independent response ownership");
        check(json(PuzzleMechanicsNative.handlePractice(v2)).contains("\"error\":\"invalidRequest\""),"v1 rejects v2 family");
        check(json(PuzzleMechanicsNative.handlePracticeV2(input)).contains("\"error\":\"invalidRequest\""),"v2 rejects v1 family");
        check(json(PuzzleMechanicsNative.handlePracticeV2(new byte[4097])).contains("\"error\":\"requestTooLarge\""),"v2 bounded oversized request");
        try {
            PuzzleMechanicsNative.handlePracticeV2(null);
            throw new AssertionError("v2 null accepted");
        } catch (NullPointerException expected) {}
        // Same new C fixture through the unchanged JNI symbol, then replay
        // only the actual accepted seed and initial entry vector.
        byte[] sudoku=("{\"schemaVersion\":2,\"operation\":\"generate\",\"family\":\"sudoku\",\"recipeVersion\":2,"
            +"\"difficulty\":\"beginner\",\"seed\":\"1\"}").getBytes(StandardCharsets.UTF_8);
        byte[] sudokuBoard=PuzzleMechanicsNative.handlePracticeV2(sudoku);
        check(Arrays.equals(sudokuBoard,Files.readAllBytes(Paths.get(args[0]+".sudoku"))),"Sudoku V2 direct C byte parity");
        String shown=json(sudokuBoard);
        check(shown.contains("\"family\":\"sudoku\"")&&shown.contains("\"size\":9")&&shown.contains("\"regions\":[")&&
            !shown.contains("\"solution\"")&&!shown.contains("\"error\""),"actual answer-free Sudoku geometry");
        int seedStart=shown.indexOf("\"seed\":\"");
        int givensStart=shown.indexOf("\"givens\":[");
        check(seedStart>=0&&givensStart>=0,"actual accepted seed and givens");
        seedStart+="\"seed\":\"".length();givensStart+="\"givens\":".length();
        int seedEnd=shown.indexOf('"',seedStart),givensEnd=shown.indexOf(']',givensStart);
        check(seedEnd>seedStart&&givensEnd>givensStart,"bounded replay fields");
        byte[] evaluate=("{\"schemaVersion\":2,\"operation\":\"evaluate\",\"family\":\"sudoku\",\"recipeVersion\":2,"
            +"\"difficulty\":\"beginner\",\"seed\":\""+shown.substring(seedStart,seedEnd)+"\",\"entries\":"
            +shown.substring(givensStart,givensEnd+1)+"}").getBytes(StandardCharsets.UTF_8);
        check(Arrays.equals(sudokuBoard,PuzzleMechanicsNative.handlePracticeV2(evaluate)),"Sudoku accepted-seed entry replay");
        byte[] malformed=("{\"schemaVersion\":2,\"operation\":\"evaluate\",\"family\":\"sudoku\",\"recipeVersion\":2,"
            +"\"difficulty\":\"beginner\",\"seed\":\"1\",\"entries\":[1]}").getBytes(StandardCharsets.UTF_8);
        String denied=json(PuzzleMechanicsNative.handlePracticeV2(malformed));
        check(denied.contains("\"error\":\"invalidInput\"")&&!denied.contains("\"numeric\""),"wrong Sudoku entry count rejected");
        for(String band : new String[]{"beginner","easy"}) {
            byte[] latin=("{\"schemaVersion\":2,\"operation\":\"generate\",\"family\":\"latinSquare\",\"recipeVersion\":2,"
                +"\"difficulty\":\""+band+"\",\"seed\":\"42\"}").getBytes(StandardCharsets.UTF_8);
            byte[] latinBoard=PuzzleMechanicsNative.handlePracticeV2(latin);
            check(Arrays.equals(latinBoard,Files.readAllBytes(Paths.get(args[0]+".latin."+band))),"Latin V2 C byte parity "+band);
            String latinShown=json(latinBoard);
            check(latinShown.contains("\"family\":\"latinSquare\"")&&latinShown.contains("\"numeric\":")&&
                !latinShown.contains("\"solution\"")&&!latinShown.contains("\"target\"")&&!latinShown.contains("\"regions\"")&&!latinShown.contains("\"error\""),
                "actual answer-free Latin Square");
            int ls=latinShown.indexOf("\"seed\":\""), lg=latinShown.indexOf("\"givens\":[");
            check(ls>=0&&lg>=0,"actual accepted seed and visible givens");
            ls+="\"seed\":\"".length();lg+="\"givens\":".length();
            int lse=latinShown.indexOf('"',ls),lge=latinShown.indexOf(']',lg);
            check(lse>ls&&lge>lg,"bounded replay fields");
            byte[] replay=("{\"schemaVersion\":2,\"operation\":\"evaluate\",\"family\":\"latinSquare\",\"recipeVersion\":2,"
                +"\"difficulty\":\""+band+"\",\"seed\":\""+latinShown.substring(ls,lse)+"\",\"entries\":"
                +latinShown.substring(lg,lge+1)+"}").getBytes(StandardCharsets.UTF_8);
            check(Arrays.equals(latinBoard,PuzzleMechanicsNative.handlePracticeV2(replay)),"Latin accepted-seed replay "+band);
            check(json(PuzzleMechanicsNative.handlePractice(latin)).contains("\"error\":\"invalidRequest\""),"V1 rejects Latin V2");
        }
        byte[] badLatin=("{\"schemaVersion\":2,\"operation\":\"evaluate\",\"family\":\"latinSquare\",\"recipeVersion\":2,"
            +"\"difficulty\":\"beginner\",\"seed\":\"42\",\"entries\":[1]}").getBytes(StandardCharsets.UTF_8);
        String latinDenied=json(PuzzleMechanicsNative.handlePracticeV2(badLatin));
        check(latinDenied.contains("\"error\":\"invalidInput\"")&&!latinDenied.contains("\"numeric\""),"wrong Latin cardinality rejected");
        System.out.println("Latin Square V2 JNI smoke: two real bands, C byte parity, replay and shape rejection passed.");
        for(String band : new String[]{"beginner","medium"}) {
            byte[] binary=("{\"schemaVersion\":2,\"operation\":\"generate\",\"family\":\"binaryPuzzle\",\"recipeVersion\":2,"
                +"\"difficulty\":\""+band+"\",\"seed\":\"314\"}").getBytes(StandardCharsets.UTF_8);
            byte[] binaryBoard=PuzzleMechanicsNative.handlePracticeV2(binary);
            check(Arrays.equals(binaryBoard,Files.readAllBytes(Paths.get(args[0]+".binary."+band))),"Binary V2 C byte parity "+band);
            String binaryShown=json(binaryBoard);
            check(binaryShown.contains("\"family\":\"binaryPuzzle\"")&&binaryShown.contains("\"numeric\":")&&binaryShown.contains("\"symbols\":[0,1]")&&
                !binaryShown.contains("\"solution\"")&&!binaryShown.contains("\"target\"")&&!binaryShown.contains("\"regions\"")&&!binaryShown.contains("\"error\""),
                "actual answer-free Binary Puzzle");
            int ls=binaryShown.indexOf("\"seed\":\""), lg=binaryShown.indexOf("\"givens\":[");
            check(ls>=0&&lg>=0,"actual accepted seed and visible givens");
            ls+="\"seed\":\"".length();lg+="\"givens\":".length();
            int lse=binaryShown.indexOf('"',ls),lge=binaryShown.indexOf(']',lg);
            check(lse>ls&&lge>lg,"bounded replay fields");
            byte[] replay=("{\"schemaVersion\":2,\"operation\":\"evaluate\",\"family\":\"binaryPuzzle\",\"recipeVersion\":2,"
                +"\"difficulty\":\""+band+"\",\"seed\":\""+binaryShown.substring(ls,lse)+"\",\"entries\":"
                +binaryShown.substring(lg,lge+1)+"}").getBytes(StandardCharsets.UTF_8);
            check(Arrays.equals(binaryBoard,PuzzleMechanicsNative.handlePracticeV2(replay)),"Binary accepted-seed replay "+band);
            check(json(PuzzleMechanicsNative.handlePractice(binary)).contains("\"error\":\"invalidRequest\""),"V1 rejects Binary V2");
        }
        byte[] badBinary=("{\"schemaVersion\":2,\"operation\":\"evaluate\",\"family\":\"binaryPuzzle\",\"recipeVersion\":2,"
            +"\"difficulty\":\"beginner\",\"seed\":\"314\",\"entries\":[1]}").getBytes(StandardCharsets.UTF_8);
        String binaryDenied=json(PuzzleMechanicsNative.handlePracticeV2(badBinary));
        check(binaryDenied.contains("\"error\":\"invalidInput\"")&&!binaryDenied.contains("\"numeric\""),"wrong Binary cardinality rejected");
        System.out.println("Binary Puzzle V2 JNI smoke: two real bands, C byte parity, replay and shape rejection passed.");
        for(String band : new String[]{"beginner","easy"}) {
            byte[] futoshiki=null, futoshikiBoard=null;
            for(int root=1;root<=8;root++){
                futoshiki=("{\"schemaVersion\":2,\"operation\":\"generate\",\"family\":\"futoshiki\",\"recipeVersion\":2,"
                    +"\"difficulty\":\""+band+"\",\"seed\":\""+root+"\"}").getBytes(StandardCharsets.UTF_8);
                futoshikiBoard=PuzzleMechanicsNative.handlePracticeV2(futoshiki);
                if(!json(futoshikiBoard).contains("\"error\":\"unavailable\""))break;
            }
            check(futoshikiBoard!=null&&!json(futoshikiBoard).contains("\"error\""),"Bounded Futoshiki witness "+band);
            check(Arrays.equals(futoshikiBoard,Files.readAllBytes(Paths.get(args[0]+".futoshiki."+band))),"Futoshiki V2 C byte parity "+band);
            String futoshikiShown=json(futoshikiBoard);
            check(futoshikiShown.contains("\"family\":\"futoshiki\"")&&futoshikiShown.contains("\"numeric\":")&&futoshikiShown.contains("\"inequalities\":[{")&&futoshikiShown.contains("\"less\":")&&futoshikiShown.contains("\"greater\":")&&
                !futoshikiShown.contains("\"solution\"")&&!futoshikiShown.contains("\"target\"")&&!futoshikiShown.contains("\"regions\"")&&!futoshikiShown.contains("\"error\""),
                "actual answer-free Futoshiki");
            int ls=futoshikiShown.indexOf("\"seed\":\""), lg=futoshikiShown.indexOf("\"givens\":[");
            check(ls>=0&&lg>=0,"actual accepted seed and visible givens");
            ls+="\"seed\":\"".length();lg+="\"givens\":".length();
            int lse=futoshikiShown.indexOf('"',ls),lge=futoshikiShown.indexOf(']',lg);
            check(lse>ls&&lge>lg,"bounded replay fields");
            byte[] replay=("{\"schemaVersion\":2,\"operation\":\"evaluate\",\"family\":\"futoshiki\",\"recipeVersion\":2,"
                +"\"difficulty\":\""+band+"\",\"seed\":\""+futoshikiShown.substring(ls,lse)+"\",\"entries\":"
                +futoshikiShown.substring(lg,lge+1)+"}").getBytes(StandardCharsets.UTF_8);
            check(Arrays.equals(futoshikiBoard,PuzzleMechanicsNative.handlePracticeV2(replay)),"Futoshiki accepted-seed replay "+band);
            check(json(PuzzleMechanicsNative.handlePractice(futoshiki)).contains("\"error\":\"invalidRequest\""),"V1 rejects Futoshiki V2");
        }
        byte[] badFutoshiki=("{\"schemaVersion\":2,\"operation\":\"evaluate\",\"family\":\"futoshiki\",\"recipeVersion\":2,"
            +"\"difficulty\":\"beginner\",\"seed\":\"314\",\"entries\":[1]}").getBytes(StandardCharsets.UTF_8);
        String futoshikiDenied=json(PuzzleMechanicsNative.handlePracticeV2(badFutoshiki));
        check(futoshikiDenied.contains("\"error\":\"invalidInput\"")&&!futoshikiDenied.contains("\"numeric\""),"wrong Futoshiki cardinality rejected");
        System.out.println("Futoshiki V2 JNI smoke: two real bands, C byte parity, replay and shape rejection passed.");
        String[] skyBands={"beginner","easy","easy","easy"};
        int[] skyRoots={1,1,23,26}, skySizes={4,4,6,7};
        for(int i=0;i<skyBands.length;i++) {
            String band=skyBands[i];
            byte[] skyscrapers=("{\"schemaVersion\":2,\"operation\":\"generate\",\"family\":\"skyscrapers\",\"recipeVersion\":2,"
                    +"\"difficulty\":\""+band+"\",\"seed\":\""+skyRoots[i]+"\"}").getBytes(StandardCharsets.UTF_8);
            byte[] skyscrapersBoard=PuzzleMechanicsNative.handlePracticeV2(skyscrapers);
            check(skyscrapersBoard!=null&&!json(skyscrapersBoard).contains("\"error\""),"Bounded Skyscrapers witness "+band);
            check(Arrays.equals(skyscrapersBoard,Files.readAllBytes(Paths.get(args[0]+".skyscrapers."+band+"."+skyRoots[i]))),"Skyscrapers V2 C byte parity "+band);
            String skyscrapersShown=json(skyscrapersBoard);
            check(skyscrapersShown.contains("\"size\":"+skySizes[i]),"Observed Skyscrapers geometry "+band);
            check(skyscrapersShown.contains("\"family\":\"skyscrapers\"")&&skyscrapersShown.contains("\"numeric\":")&&skyscrapersShown.contains("\"rowClues\":[[")&&skyscrapersShown.contains("\"columnClues\":[[")&&!skyscrapersShown.contains("\"inequalities\"")&&
                !skyscrapersShown.contains("\"solution\"")&&!skyscrapersShown.contains("\"target\"")&&!skyscrapersShown.contains("\"regions\"")&&!skyscrapersShown.contains("\"error\""),
                "actual answer-free Skyscrapers");
            int ls=skyscrapersShown.indexOf("\"seed\":\""), lg=skyscrapersShown.indexOf("\"givens\":[");
            check(ls>=0&&lg>=0,"actual accepted seed and visible givens");
            ls+="\"seed\":\"".length();lg+="\"givens\":".length();
            int lse=skyscrapersShown.indexOf('"',ls),lge=skyscrapersShown.indexOf(']',lg);
            check(lse>ls&&lge>lg,"bounded replay fields");
            byte[] replay=("{\"schemaVersion\":2,\"operation\":\"evaluate\",\"family\":\"skyscrapers\",\"recipeVersion\":2,"
                +"\"difficulty\":\""+band+"\",\"seed\":\""+skyscrapersShown.substring(ls,lse)+"\",\"entries\":"
                +skyscrapersShown.substring(lg,lge+1)+"}").getBytes(StandardCharsets.UTF_8);
            check(Arrays.equals(skyscrapersBoard,PuzzleMechanicsNative.handlePracticeV2(replay)),"Skyscrapers accepted-seed replay "+band);
            check(json(PuzzleMechanicsNative.handlePractice(skyscrapers)).contains("\"error\":\"invalidRequest\""),"V1 rejects Skyscrapers V2");
        }
        byte[] badSkyscrapers=("{\"schemaVersion\":2,\"operation\":\"evaluate\",\"family\":\"skyscrapers\",\"recipeVersion\":2,"
            +"\"difficulty\":\"beginner\",\"seed\":\"314\",\"entries\":[1]}").getBytes(StandardCharsets.UTF_8);
        String skyscrapersDenied=json(PuzzleMechanicsNative.handlePracticeV2(badSkyscrapers));
        check(skyscrapersDenied.contains("\"error\":\"invalidInput\"")&&!skyscrapersDenied.contains("\"numeric\""),"wrong Skyscrapers cardinality rejected");
        System.out.println("Skyscrapers V2 JNI smoke: two real bands, C byte parity, replay and shape rejection passed.");
        String[] dotsBands={"beginner","beginner","easy","easy","easy","easy"};
        int[] dotsRoots={1,3,1,10,23,66}, dotsSizes={4,5,6,7,5,4};
        for(int i=0;i<dotsBands.length;i++) {
            String band=dotsBands[i];
            byte[] dots=("{\"schemaVersion\":2,\"operation\":\"generate\",\"family\":\"dots\",\"recipeVersion\":2,"
                    +"\"difficulty\":\""+band+"\",\"seed\":\""+dotsRoots[i]+"\"}").getBytes(StandardCharsets.UTF_8);
            byte[] dotsBoard=PuzzleMechanicsNative.handlePracticeV2(dots);
            check(dotsBoard!=null&&!json(dotsBoard).contains("\"error\""),"Bounded Dots witness "+band);
            check(Arrays.equals(dotsBoard,Files.readAllBytes(Paths.get(args[0]+".dots."+band+"."+dotsRoots[i]))),"Dots V2 C byte parity "+band);
            String dotsShown=json(dotsBoard);
            check(dotsShown.contains("\"size\":"+dotsSizes[i]),"Observed Dots geometry "+band);
            check(dotsShown.contains("\"family\":\"dots\"")&&dotsShown.contains("\"numeric\":")&&dotsShown.contains("\"dotLayout\":[")&&!dotsShown.contains("\"rowClues\"")&&!dotsShown.contains("\"columnClues\"")&&!dotsShown.contains("\"inequalities\"")&&
                !dotsShown.contains("\"solution\"")&&!dotsShown.contains("\"target\"")&&!dotsShown.contains("\"regions\"")&&!dotsShown.contains("\"error\""),
                "actual answer-free Dots");
            int ls=dotsShown.indexOf("\"seed\":\""), lg=dotsShown.indexOf("\"givens\":[");
            check(ls>=0&&lg>=0,"actual accepted seed and visible givens");
            ls+="\"seed\":\"".length();lg+="\"givens\":".length();
            int lse=dotsShown.indexOf('"',ls),lge=dotsShown.indexOf(']',lg);
            check(lse>ls&&lge>lg,"bounded replay fields");
            byte[] replay=("{\"schemaVersion\":2,\"operation\":\"evaluate\",\"family\":\"dots\",\"recipeVersion\":2,"
                +"\"difficulty\":\""+band+"\",\"seed\":\""+dotsShown.substring(ls,lse)+"\",\"entries\":"
                +dotsShown.substring(lg,lge+1)+"}").getBytes(StandardCharsets.UTF_8);
            check(Arrays.equals(dotsBoard,PuzzleMechanicsNative.handlePracticeV2(replay)),"Dots accepted-seed replay "+band);
            check(json(PuzzleMechanicsNative.handlePractice(dots)).contains("\"error\":\"invalidRequest\""),"V1 rejects Dots V2");
        }
        byte[] badDots=("{\"schemaVersion\":2,\"operation\":\"evaluate\",\"family\":\"dots\",\"recipeVersion\":2,"
            +"\"difficulty\":\"beginner\",\"seed\":\"314\",\"entries\":[1]}").getBytes(StandardCharsets.UTF_8);
        String dotsDenied=json(PuzzleMechanicsNative.handlePracticeV2(badDots));
        check(dotsDenied.contains("\"error\":\"invalidInput\"")&&!dotsDenied.contains("\"numeric\""),"wrong Dots cardinality rejected");
        System.out.println("Dots V2 JNI smoke: two real bands, C byte parity, replay and shape rejection passed.");
        String[] jigsawSudokuBands={"beginner","easy","easy","easy"};
        int[] jigsawSudokuRoots={1,1,9,37}, jigsawSudokuSizes={6,6,7,8};
        for(int i=0;i<jigsawSudokuBands.length;i++) {
            String band=jigsawSudokuBands[i];
            byte[] jigsawSudoku=("{\"schemaVersion\":2,\"operation\":\"generate\",\"family\":\"jigsawSudoku\",\"recipeVersion\":2,"
                    +"\"difficulty\":\""+band+"\",\"seed\":\""+jigsawSudokuRoots[i]+"\"}").getBytes(StandardCharsets.UTF_8);
            byte[] jigsawSudokuBoard=PuzzleMechanicsNative.handlePracticeV2(jigsawSudoku);
            check(jigsawSudokuBoard!=null&&!json(jigsawSudokuBoard).contains("\"error\""),"Bounded Jigsaw Sudoku witness "+band);
            check(Arrays.equals(jigsawSudokuBoard,Files.readAllBytes(Paths.get(args[0]+".jigsawSudoku."+band+"."+jigsawSudokuRoots[i]))),"Jigsaw Sudoku V2 C byte parity "+band);
            String jigsawSudokuShown=json(jigsawSudokuBoard);
            check(jigsawSudokuShown.contains("\"size\":"+jigsawSudokuSizes[i]),"Observed Jigsaw Sudoku geometry "+band);
            check(jigsawSudokuShown.contains("\"family\":\"jigsawSudoku\"")&&jigsawSudokuShown.contains("\"numeric\":")&&jigsawSudokuShown.contains("\"regions\":[")&&!jigsawSudokuShown.contains("\"rowClues\"")&&!jigsawSudokuShown.contains("\"columnClues\"")&&!jigsawSudokuShown.contains("\"inequalities\"")&&
                !jigsawSudokuShown.contains("\"solution\"")&&!jigsawSudokuShown.contains("\"target\"")&&!jigsawSudokuShown.contains("\"dotLayout\"")&&!jigsawSudokuShown.contains("\"error\""),
                "actual answer-free Jigsaw Sudoku");
            int ls=jigsawSudokuShown.indexOf("\"seed\":\""), lg=jigsawSudokuShown.indexOf("\"givens\":[");
            check(ls>=0&&lg>=0,"actual accepted seed and visible givens");
            ls+="\"seed\":\"".length();lg+="\"givens\":".length();
            int lse=jigsawSudokuShown.indexOf('"',ls),lge=jigsawSudokuShown.indexOf(']',lg);
            check(lse>ls&&lge>lg,"bounded replay fields");
            byte[] replay=("{\"schemaVersion\":2,\"operation\":\"evaluate\",\"family\":\"jigsawSudoku\",\"recipeVersion\":2,"
                +"\"difficulty\":\""+band+"\",\"seed\":\""+jigsawSudokuShown.substring(ls,lse)+"\",\"entries\":"
                +jigsawSudokuShown.substring(lg,lge+1)+"}").getBytes(StandardCharsets.UTF_8);
            check(Arrays.equals(jigsawSudokuBoard,PuzzleMechanicsNative.handlePracticeV2(replay)),"Jigsaw Sudoku accepted-seed replay "+band);
            check(json(PuzzleMechanicsNative.handlePractice(jigsawSudoku)).contains("\"error\":\"invalidRequest\""),"V1 rejects Jigsaw Sudoku V2");
        }
        byte[] badJigsawSudoku=("{\"schemaVersion\":2,\"operation\":\"evaluate\",\"family\":\"jigsawSudoku\",\"recipeVersion\":2,"
            +"\"difficulty\":\"beginner\",\"seed\":\"314\",\"entries\":[1]}").getBytes(StandardCharsets.UTF_8);
        String jigsawSudokuDenied=json(PuzzleMechanicsNative.handlePracticeV2(badJigsawSudoku));
        check(jigsawSudokuDenied.contains("\"error\":\"invalidInput\"")&&!jigsawSudokuDenied.contains("\"numeric\""),"wrong Jigsaw Sudoku cardinality rejected");
        System.out.println("Jigsaw Sudoku V2 JNI smoke: two real bands, C byte parity, replay and shape rejection passed.");
        String[] sumCagesBands={"beginner","easy","easy"};
        int[] sumCagesRoots={1,1,25}, sumCagesSizes={6,6,9};
        for(int i=0;i<sumCagesBands.length;i++) {
            String band=sumCagesBands[i];
            byte[] sumCages=("{\"schemaVersion\":2,\"operation\":\"generate\",\"family\":\"sumCages\",\"recipeVersion\":2,"
                    +"\"difficulty\":\""+band+"\",\"seed\":\""+sumCagesRoots[i]+"\"}").getBytes(StandardCharsets.UTF_8);
            byte[] sumCagesBoard=PuzzleMechanicsNative.handlePracticeV2(sumCages);
            check(sumCagesBoard!=null&&!json(sumCagesBoard).contains("\"error\""),"Bounded Sum Cages witness "+band);
            check(Arrays.equals(sumCagesBoard,Files.readAllBytes(Paths.get(args[0]+".sumCages."+band+"."+sumCagesRoots[i]))),"Sum Cages V2 C byte parity "+band);
            String sumCagesShown=json(sumCagesBoard);
            check(sumCagesShown.contains("\"size\":"+sumCagesSizes[i]),"Observed Sum Cages geometry "+band);
            check(sumCagesShown.contains("\"family\":\"sumCages\"")&&sumCagesShown.contains("\"numeric\":")&&sumCagesShown.contains("\"regions\":[")&&!sumCagesShown.contains("\"rowClues\"")&&!sumCagesShown.contains("\"columnClues\"")&&!sumCagesShown.contains("\"inequalities\"")&&
                !sumCagesShown.contains("\"solution\"")&&sumCagesShown.contains("\"cages\":[")&&sumCagesShown.contains("\"target\":")&&sumCagesShown.contains("\"operation\":\"add\"")&&!sumCagesShown.contains("\"dotLayout\"")&&!sumCagesShown.contains("\"error\""),
                "actual answer-free Sum Cages");
            int ls=sumCagesShown.indexOf("\"seed\":\""), lg=sumCagesShown.indexOf("\"givens\":[");
            check(ls>=0&&lg>=0,"actual accepted seed and visible givens");
            ls+="\"seed\":\"".length();lg+="\"givens\":".length();
            int lse=sumCagesShown.indexOf('"',ls),lge=sumCagesShown.indexOf(']',lg);
            check(lse>ls&&lge>lg,"bounded replay fields");
            byte[] replay=("{\"schemaVersion\":2,\"operation\":\"evaluate\",\"family\":\"sumCages\",\"recipeVersion\":2,"
                +"\"difficulty\":\""+band+"\",\"seed\":\""+sumCagesShown.substring(ls,lse)+"\",\"entries\":"
                +sumCagesShown.substring(lg,lge+1)+"}").getBytes(StandardCharsets.UTF_8);
            check(Arrays.equals(sumCagesBoard,PuzzleMechanicsNative.handlePracticeV2(replay)),"Sum Cages accepted-seed replay "+band);
            check(json(PuzzleMechanicsNative.handlePractice(sumCages)).contains("\"error\":\"invalidRequest\""),"V1 rejects Sum Cages V2");
        }
        byte[] badSumCages=("{\"schemaVersion\":2,\"operation\":\"evaluate\",\"family\":\"sumCages\",\"recipeVersion\":2,"
            +"\"difficulty\":\"beginner\",\"seed\":\"314\",\"entries\":[1]}").getBytes(StandardCharsets.UTF_8);
        String sumCagesDenied=json(PuzzleMechanicsNative.handlePracticeV2(badSumCages));
        check(sumCagesDenied.contains("\"error\":\"invalidInput\"")&&!sumCagesDenied.contains("\"numeric\""),"wrong Sum Cages cardinality rejected");
        System.out.println("Sum Cages V2 JNI smoke: two real bands, C byte parity, replay and shape rejection passed.");
        checkCageMath(args[0],"beginner","1",4);
        checkCageMath(args[0]+".solar7","easy","10",7);
        String[] cageMathBands={"beginner","easy","easy","easy","easy","easy","easy","easy","easy","easy"};
        int[] cageMathRoots={1,1,25,42,597,3,9,10,15,26};
        String[] cageMathAccepted={"1","1","748012510176087423","42","597","770891538066463109","9","10","15","26"};
        for(int i=0;i<cageMathBands.length;i++) {
            String band=cageMathBands[i];
            byte[] cageMath=("{\"schemaVersion\":2,\"operation\":\"generate\",\"family\":\"cageMath\",\"recipeVersion\":2,"
                    +"\"difficulty\":\""+band+"\",\"seed\":\""+cageMathRoots[i]+"\"}").getBytes(StandardCharsets.UTF_8);
            byte[] cageMathBoard=PuzzleMechanicsNative.handlePracticeV2(cageMath);
            check(cageMathBoard!=null&&!json(cageMathBoard).contains("\"error\""),"Bounded Cage Math witness "+band);
            check(Arrays.equals(cageMathBoard,Files.readAllBytes(Paths.get(args[0]+".cageMath."+band+"."+cageMathRoots[i]))),"Cage Math V2 C byte parity "+band);
            String cageMathShown=json(cageMathBoard);
            check(cageMathShown.contains("\"family\":\"cageMath\"")&&cageMathShown.contains("\"numeric\":")&&!cageMathShown.contains("\"regions\"")&&!cageMathShown.contains("\"rowClues\"")&&!cageMathShown.contains("\"columnClues\"")&&!cageMathShown.contains("\"inequalities\"")&&
                !cageMathShown.contains("\"solution\"")&&cageMathShown.contains("\"cages\":[")&&cageMathShown.contains("\"target\":")&&cageMathShown.contains("\"operation\":\"add\"")&&!cageMathShown.contains("\"dotLayout\"")&&!cageMathShown.contains("\"error\""),
                "actual answer-free Cage Math");
            int ls=cageMathShown.indexOf("\"seed\":\""), lg=cageMathShown.indexOf("\"givens\":[");
            check(ls>=0&&lg>=0,"actual accepted seed and visible givens");
            ls+="\"seed\":\"".length();lg+="\"givens\":".length();
            int lse=cageMathShown.indexOf('"',ls),lge=cageMathShown.indexOf(']',lg);
            check(lse>ls&&lge>lg,"bounded replay fields");
            check(cageMathShown.substring(ls,lse).equals(cageMathAccepted[i]),"Cage Math expected accepted seed");
            byte[] replay=("{\"schemaVersion\":2,\"operation\":\"evaluate\",\"family\":\"cageMath\",\"recipeVersion\":2,"
                +"\"difficulty\":\""+band+"\",\"seed\":\""+cageMathShown.substring(ls,lse)+"\",\"entries\":"
                +cageMathShown.substring(lg,lge+1)+"}").getBytes(StandardCharsets.UTF_8);
            check(Arrays.equals(cageMathBoard,PuzzleMechanicsNative.handlePracticeV2(replay)),"Cage Math accepted-seed replay "+band);
            if(cageMathRoots[i]==25) {
                byte[] wrongRoot=new String(replay,StandardCharsets.UTF_8).replace("\"seed\":\"748012510176087423\"","\"seed\":\"25\"").getBytes(StandardCharsets.UTF_8);
                check(json(PuzzleMechanicsNative.handlePracticeV2(wrongRoot)).contains("\"error\":\"unavailable\""),"Unaccepted root cannot replay");
            }
            check(json(PuzzleMechanicsNative.handlePractice(cageMath)).contains("\"error\":\"invalidRequest\""),"V1 rejects Cage Math V2");
        }
        byte[] badCageMath=("{\"schemaVersion\":2,\"operation\":\"evaluate\",\"family\":\"cageMath\",\"recipeVersion\":2,"
            +"\"difficulty\":\"beginner\",\"seed\":\"314\",\"entries\":[1]}").getBytes(StandardCharsets.UTF_8);
        String cageMathDenied=json(PuzzleMechanicsNative.handlePracticeV2(badCageMath));
        check(cageMathDenied.contains("\"error\":\"invalidInput\"")&&!cageMathDenied.contains("\"numeric\""),"wrong Cage Math cardinality rejected");
        System.out.println("Cage Math V2 JNI smoke: two real bands, C byte parity, replay and shape rejection passed.");
        String[] numberPyramidBands={"beginner","easy"};
        int[] numberPyramidRoots={7,7};
        for(int i=0;i<numberPyramidBands.length;i++) {
            String band=numberPyramidBands[i];
            byte[] numberPyramid=("{\"schemaVersion\":2,\"operation\":\"generate\",\"family\":\"numberPyramid\",\"recipeVersion\":1,"
                    +"\"difficulty\":\""+band+"\",\"seed\":\""+numberPyramidRoots[i]+"\"}").getBytes(StandardCharsets.UTF_8);
            byte[] numberPyramidBoard=PuzzleMechanicsNative.handlePracticeV2(numberPyramid);
            check(numberPyramidBoard!=null&&!json(numberPyramidBoard).contains("\"error\""),"Bounded Number Pyramid witness "+band);
            check(Arrays.equals(numberPyramidBoard,Files.readAllBytes(Paths.get(args[0]+".numberPyramid."+band+"."+numberPyramidRoots[i]))),"Number Pyramid V2 C byte parity "+band);
            String numberPyramidShown=json(numberPyramidBoard);
            check(numberPyramidShown.contains("\"family\":\"numberPyramid\"")&&numberPyramidShown.contains("\"pyramid\":")&&
                numberPyramidShown.contains("\"rows\":5")&&numberPyramidShown.contains("\"maximumValue\":144")&&numberPyramidShown.contains("\"sums\":[")&&
                !numberPyramidShown.contains("\"numeric\"")&&!numberPyramidShown.contains("\"solution\"")&&!numberPyramidShown.contains("\"error\""),
                "actual answer-free Number Pyramid");
            int ls=numberPyramidShown.indexOf("\"seed\":\""), lg=numberPyramidShown.indexOf("\"givens\":[");
            check(ls>=0&&lg>=0,"actual accepted seed and visible givens");
            ls+="\"seed\":\"".length();lg+="\"givens\":".length();
            int lse=numberPyramidShown.indexOf('"',ls),lge=numberPyramidShown.indexOf(']',lg);
            check(lse>ls&&lge>lg,"bounded replay fields");
            byte[] replay=("{\"schemaVersion\":2,\"operation\":\"evaluate\",\"family\":\"numberPyramid\",\"recipeVersion\":1,"
                +"\"difficulty\":\""+band+"\",\"seed\":\""+numberPyramidShown.substring(ls,lse)+"\",\"entries\":"
                +numberPyramidShown.substring(lg,lge+1)+"}").getBytes(StandardCharsets.UTF_8);
            check(Arrays.equals(numberPyramidBoard,PuzzleMechanicsNative.handlePracticeV2(replay)),"Number Pyramid accepted-seed replay "+band);
            check(json(PuzzleMechanicsNative.handlePractice(numberPyramid)).contains("\"error\":\"invalidRequest\""),"V1 rejects Number Pyramid V2");
        }
        byte[] badNumberPyramid=("{\"schemaVersion\":2,\"operation\":\"evaluate\",\"family\":\"numberPyramid\",\"recipeVersion\":1,"
            +"\"difficulty\":\"beginner\",\"seed\":\"314\",\"entries\":[1]}").getBytes(StandardCharsets.UTF_8);
        String numberPyramidDenied=json(PuzzleMechanicsNative.handlePracticeV2(badNumberPyramid));
        check(numberPyramidDenied.contains("\"error\":\"invalidInput\"")&&!numberPyramidDenied.contains("\"pyramid\""),"wrong Number Pyramid cardinality rejected");
        System.out.println("Number Pyramid V2 JNI smoke: two real bands, C byte parity, replay and shape rejection passed.");
        for(String family:new String[]{"pretwa","dashGuti","terhuchu"}) for(String band:new String[]{"beginner","easy","medium"}) {
            String prefix="{\"schemaVersion\":2,\"family\":\""+family+"\",\"recipeVersion\":1,\"difficulty\":\""+band+"\",\"seed\":\"42\"";
            byte[] start=(prefix+",\"operation\":\"generate\"}").getBytes(StandardCharsets.UTF_8);
            byte[] board=PuzzleMechanicsNative.handlePracticeV2(start);
            String leapShown=json(board);
            check(leapShown.contains("\"leap\":")&&leapShown.contains("\"coordinateScale\":10000")&&leapShown.contains("\"status\":\"playing\"")&&!leapShown.contains("\"hint\"")&&!leapShown.contains("\"solution\"")&&!leapShown.contains("\"error\""),"Actual leap tactic "+family+" "+band);
            check(Arrays.equals(board,Files.readAllBytes(Paths.get(args[0]+"."+family+"."+band+".42"))),"Leap tactic C/JNI byte parity");
            byte[] empty=(prefix+",\"operation\":\"evaluate\",\"moves\":[]}").getBytes(StandardCharsets.UTF_8);
            check(Arrays.equals(board,PuzzleMechanicsNative.handlePracticeV2(empty)),"Leap tactic empty history replay");
            byte[] illegal=(prefix+",\"operation\":\"evaluate\",\"moves\":[{\"from\":-1,\"to\":0}]}").getBytes(StandardCharsets.UTF_8);
            check(json(PuzzleMechanicsNative.handlePracticeV2(illegal)).contains("\"error\":\"invalidInput\""),"Out of range hop rejected");
            check(json(PuzzleMechanicsNative.handlePractice(start)).contains("\"error\":\"invalidRequest\""),"V1 rejects leap tactics");
        }
        System.out.println("Leap tactics V2 JNI smoke: nine family-band C byte parity and typed replay checks.");
        String[] regionalFamilies={"tigerTrap","tigerTrap","seedCapture","seedCapture","seedCapture","ringMaze"};
        String[] regionalBands={"beginner","easy","beginner","easy","medium","beginner"};
        int[] regionalSeeds={42,42,1,1,1,1};
        String[] regionalPayloads={"\"tiger\":","\"tiger\":","\"seedCapture\":","\"seedCapture\":","\"seedCapture\":","\"maze\":"};
        for(int i=0;i<regionalFamilies.length;i++){
            String prefix="{\"schemaVersion\":2,\"family\":\""+regionalFamilies[i]+"\",\"recipeVersion\":1,\"difficulty\":\""+regionalBands[i]+"\",\"seed\":\""+regionalSeeds[i]+"\"";
            byte[] start=(prefix+",\"operation\":\"generate\"}").getBytes(StandardCharsets.UTF_8);
            byte[] regionalBoard=PuzzleMechanicsNative.handlePracticeV2(start);String regionalShown=json(regionalBoard);
            check(regionalShown.contains(regionalPayloads[i])&&!regionalShown.contains("\"hint\"")&&!regionalShown.contains("\"solution\"")&&!regionalShown.contains("\"error\""),"Actual regional board");
            check(Arrays.equals(regionalBoard,Files.readAllBytes(Paths.get(args[0]+"."+regionalFamilies[i]+"."+regionalBands[i]+"."+regionalSeeds[i]))),"Regional C/JNI byte parity");
            byte[] evaluateRegional=(prefix+",\"operation\":\"evaluate\",\""+(i<2?"moves":"inputs")+"\":[]}").getBytes(StandardCharsets.UTF_8);
            check(Arrays.equals(regionalBoard,PuzzleMechanicsNative.handlePracticeV2(evaluateRegional)),"Regional empty history replay");
        }
        String[] markFamilies={"nonogram","queens","lightUp","loneNumbers","mineLogic","mineLogic"};
        String[] markBands={"beginner","beginner","easy","easy","beginner","easy"};
        for(int i=0;i<markFamilies.length;i++){
            String prefix="{\"schemaVersion\":2,\"family\":\""+markFamilies[i]+"\",\"recipeVersion\":2,\"difficulty\":\""+markBands[i]+"\"";
            byte[] start=(prefix+",\"seed\":\"20270102\",\"operation\":\"generate\"}").getBytes(StandardCharsets.UTF_8);
            byte[] board=PuzzleMechanicsNative.handlePracticeV2(start);
            String markShown=json(board);
            check(markShown.contains("\"markGrid\":")&&!markShown.contains("\"error\"")&&!markShown.contains("\"solution\""),"Answer-free shared mark grid");
            check(Arrays.equals(board,Files.readAllBytes(Paths.get(args[0]+"."+markFamilies[i]+"."+markBands[i]+".20270102"))),"Mark grid actual C/JNI byte parity");
            int markSeedStart=markShown.indexOf("\"seed\":\"")+"\"seed\":\"".length();
            int markSeedEnd=markShown.indexOf('"',markSeedStart);
            int markGivenStart=markShown.indexOf("\"givens\":[")+"\"givens\":".length();
            int markGivenEnd=markShown.indexOf(']',markGivenStart);
            check(markSeedStart>="\"seed\":\"".length()&&markSeedEnd>markSeedStart&&markGivenStart>="\"givens\":".length()&&markGivenEnd>markGivenStart,"Public seed and givens");
            byte[] replay=(prefix+",\"seed\":\""+markShown.substring(markSeedStart,markSeedEnd)+"\",\"operation\":\"evaluate\",\"entries\":"+markShown.substring(markGivenStart,markGivenEnd+1)+"}").getBytes(StandardCharsets.UTF_8);
            check(Arrays.equals(board,PuzzleMechanicsNative.handlePracticeV2(replay)),"Mark grid accepted-seed replay");
        }
        System.out.println("Six shared mark-grid JNI witnesses: direct C parity and replay.");
        for(String moveFamily:new String[]{"pegSolitaire","sowing","storehouseSowing","towerOfHanoi","waterJugs","slidingTiles"}){
            String prefix="{\"schemaVersion\":2,\"family\":\""+moveFamily+"\",\"recipeVersion\":2,\"difficulty\":\"beginner\"";
            byte[] start=(prefix+",\"seed\":\"20270102\",\"operation\":\"generate\"}").getBytes(StandardCharsets.UTF_8);
            byte[] board=PuzzleMechanicsNative.handlePracticeV2(start);
            String moveShown=json(board);
            check(moveShown.contains("\"moveBoard\":")&&!moveShown.contains("\"error\"")&&!moveShown.contains("\"solution\""),"Answer-free shared move board");
            check(Arrays.equals(board,Files.readAllBytes(Paths.get(args[0]+"."+moveFamily+".beginner.20270102"))),"Move board actual C/JNI byte parity");
            int moveSeedStart=moveShown.indexOf("\"seed\":\"")+"\"seed\":\"".length();
            int moveSeedEnd=moveShown.indexOf('"',moveSeedStart);
            check(moveSeedStart>="\"seed\":\"".length()&&moveSeedEnd>moveSeedStart,"Public accepted seed");
            String replayPrefix=prefix+",\"seed\":\""+moveShown.substring(moveSeedStart,moveSeedEnd)+"\",\"operation\":\"evaluate\",\"moves\":";
            byte[] empty=(replayPrefix+"[]}").getBytes(StandardCharsets.UTF_8);
            check(Arrays.equals(board,PuzzleMechanicsNative.handlePracticeV2(empty)),"Move board accepted-seed replay");
            byte[] illegal=(replayPrefix+"[{\"from\":-1,\"to\":0}]}").getBytes(StandardCharsets.UTF_8);
            check(json(PuzzleMechanicsNative.handlePracticeV2(illegal)).contains("\"error\":\"invalidInput\""),"Out of range classic move rejected");
        }
        System.out.println("Six shared move-board JNI witnesses: direct C parity and replay.");
        System.out.println("Regional V2 JNI smoke: six family-band C parity and replay.");
        System.out.println("Sudoku V2 JNI smoke: actual answer-free C parity, exact entry replay and shape rejection passed.");
        System.out.println("Practice v2 JNI smoke: actual answer-free bytes match direct C, mutual schema rejection and bounded ownership passed.");
        System.out.println("Practice JNI smoke: direct C byte parity, independent buffer, legacy separation and bounded errors passed.");
    }
}
