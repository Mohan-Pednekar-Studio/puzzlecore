#include "puzzle_mechanics_wire.h"
#include <assert.h>
#include <stdio.h>
#include <string.h>

static uint8_t a[PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES+1];
static uint8_t b[PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES+1];

static int contains(const uint8_t *data,uint32_t n,const char *text) {
    const size_t m=strlen(text);
    if(m>n)return 0;
    for(size_t i=0;i<=n-m;i++)if(memcmp(data+i,text,m)==0)return 1;
    return 0;
}

// Find bounded canonical JSON tokens for the smoke replay. No rule
// implementation or answer extraction is needed by the C consumer.
static const uint8_t *find_text(const uint8_t *data,uint32_t n,const char *text) {
    const size_t m=strlen(text);
    if(m>n)return NULL;
    for(size_t i=0;i<=n-m;i++)if(memcmp(data+i,text,m)==0)return data+i+m;
    return NULL;
}

// Inspect only the public given vector, then ask Check for every possible
// value in its first blank. Exactly one is correct; no answer is persisted.
static void check_cage_math(int argc, char **argv, const char *band, const char *seed, int size, const char *suffix) {
    char generate[4096];
    assert(snprintf(generate,sizeof generate,"{\"schemaVersion\":2,\"operation\":\"generate\",\"family\":\"cageMath\",\"recipeVersion\":2,\"difficulty\":\"%s\",\"seed\":\"%s\"}",band,seed)>0);
    const char *record = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa";
    uint32_t n=0,m=0;
    memset(a,0xA5,sizeof a);memset(b,0xA5,sizeof b);
    assert(practice_wire_v2_handle((const uint8_t*)generate,(uint32_t)strlen(generate),a,65536,&n)==0);
    const uint8_t *givens=find_text(a,n,"\"givens\":");
    assert(givens && *givens=='[');
    const uint8_t *end=memchr(givens,']',n-(size_t)(givens-a));
    assert(end && end>=givens && (size_t)(end-givens+1)<512);
    char initial[512] = {0}, entries[512] = {0};
    memcpy(initial,givens,(size_t)(end-givens+1));
    const char *blank=strstr(initial,"null");assert(blank);
    const char *format = "\"family\":\"cageMath\",\"recipeVersion\":2,\"difficulty\":\"%s\",\"seed\":\"%s\",\"recordIdentity\":\"%s\",\"entries\":%s";
    char tuple[1024], first_wrong[512]={0}, request[4096], expected[1024];int zero=0,wrong=0;
    for (int digit=1;digit<=size;digit++) {
        assert(snprintf(entries,sizeof entries,"%.*s%d%s",(int)(blank-initial),initial,digit,blank+4)>0);
        assert(snprintf(tuple,sizeof tuple,format,band,seed,record,entries)>0);
        assert(snprintf(request,sizeof request,"{\"schemaVersion\":1,\"operation\":\"check\",%s}",tuple)>0);
        memset(b,0xA5,sizeof b);
        assert(practice_check_v1_handle((const uint8_t*)request,(uint32_t)strlen(request),b,65536,&m)==0 && b[m]==0xA5);
        const char *right = "{\"schemaVersion\":1,\"wrongCount\":0}";
        const char *incorrect = "{\"schemaVersion\":1,\"wrongCount\":1}";
        if(m==strlen(right)&&memcmp(b,right,m)==0) zero++;
        else {
            assert(m==strlen(incorrect)&&memcmp(b,incorrect,m)==0);wrong++;
            if(!first_wrong[0]) strcpy(first_wrong,entries);
        }
    }
    assert(zero==1&&wrong==size-1);
    assert(snprintf(tuple,sizeof tuple,format,band,seed,record,first_wrong)>0);
    assert(snprintf(request,sizeof request,"{\"operation\":\"check\",\"schemaVersion\":1,%s}",tuple)>0);
    memset(b,0xA5,sizeof b);
    assert(practice_check_v1_handle((const uint8_t*)request,(uint32_t)strlen(request),b,65536,&m)==0 && b[m]==0xA5);
    uint8_t guard=0x7f; uint32_t needed=0;
    assert(practice_check_v1_handle((const uint8_t*)request,(uint32_t)strlen(request),&guard,1,&needed)==PUZZLE_WIRE_V1_INSUFFICIENT_CAPACITY);
    assert(guard==0x7f && needed==m);
    assert(practice_wire_v2_handle((const uint8_t*)request,(uint32_t)strlen(request),a,65536,&needed)==0 && contains(a,needed,"\"error\""));
    if(argc==2) {
        char sidecar[4096];assert(snprintf(sidecar,sizeof sidecar,"%s%s.check",argv[1],suffix)>0);
        FILE *f=fopen(sidecar,"wb");assert(f && fwrite(b,1,m,f)==m && fclose(f)==0);
    }
    assert(snprintf(request,sizeof request,"{\"schemaVersion\":1,\"operation\":\"removeWrong\",%s,\"confirmed\":false,\"preview\":{%s,\"wrongCount\":1}}",tuple,tuple)>0);
    assert(practice_check_v1_handle((const uint8_t*)request,(uint32_t)strlen(request),b,65536,&m)==0 && contains(b,m,"\"error\":\"staleOrUnconfirmedPreview\""));
    assert(snprintf(request,sizeof request,"{\"schemaVersion\":1,\"operation\":\"removeWrong\",%s,\"confirmed\":true,\"preview\":{%s,\"wrongCount\":1}}",tuple,tuple)>0);
    assert(snprintf(expected,sizeof expected,"{\"entries\":%s,\"schemaVersion\":1}",initial)>0);
    memset(b,0xA5,sizeof b);
    assert(practice_check_v1_handle((const uint8_t*)request,(uint32_t)strlen(request),b,65536,&m)==0 && m==strlen(expected) && memcmp(b,expected,m)==0 && b[m]==0xA5);
    if(argc==2) {
        char sidecar[4096];assert(snprintf(sidecar,sizeof sidecar,"%s%s.remove",argv[1],suffix)>0);
        FILE *f=fopen(sidecar,"wb");assert(f && fwrite(b,1,m,f)==m && fclose(f)==0);
    }
    assert(practice_check_v1_handle(NULL,UINT32_MAX,b,65536,&m)==0 && contains(b,m,"\"error\":\"requestTooLarge\""));
    assert(practice_check_v1_handle(NULL,1,b,65536,&m)==PUZZLE_WIRE_V1_INVALID_ARGUMENTS && m==0);
    const char *duplicate="{\"schemaVersion\":1,\"schemaVersion\":1}";
    assert(practice_check_v1_handle((const uint8_t*)duplicate,(uint32_t)strlen(duplicate),b,65536,&m)==0 && contains(b,m,"\"error\":\"invalidRequest\""));
    printf("Cage Math Check C ABI: %s %dx%d one true digit, count-only preview, confirmed remove and exact ownership.\n",band,size,size);
}

static void check_capabilities(int argc, char **argv) {
    uint32_t n=123,m=456;
    memset(a,0xA5,sizeof a); memset(b,0xA5,sizeof b);
    assert(practice_capabilities_v1_read(NULL,0,&n)==PUZZLE_WIRE_V1_INSUFFICIENT_CAPACITY);
    assert(n>0 && n<PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES);
    assert(practice_capabilities_v1_read(a,n-1,&m)==PUZZLE_WIRE_V1_INSUFFICIENT_CAPACITY && n==m);
    for(uint32_t i=0;i<n;i++)assert(a[i]==0xA5);
    assert(practice_capabilities_v1_read(NULL,1,&m)==PUZZLE_WIRE_V1_INVALID_ARGUMENTS && m==0);
    assert(practice_capabilities_v1_read(a,n,NULL)==PUZZLE_WIRE_V1_INVALID_ARGUMENTS);
    assert(a[0]==0xA5);
    assert(practice_capabilities_v1_read(a,n,&m)==PUZZLE_WIRE_V1_OK && n==m && a[m]==0xA5);
    assert(practice_capabilities_v1_read(b,PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES,&m)==PUZZLE_WIRE_V1_OK && n==m);
    assert(memcmp(a,b,n)==0 && b[m]==0xA5);
    assert(contains(a,n,"\"schemaVersion\":1") && contains(a,n,"\"families\":") &&
           contains(a,n,"\"id\":\"takuzu\"") && contains(a,n,"\"family\":\"binaryPuzzle\"") &&
           !contains(a,n,"\"solution\":") && !contains(a,n,"\"seed\":"));
    if(argc==2) {
        char sidecar[4096];
        int length=snprintf(sidecar,sizeof sidecar,"%s.capabilities",argv[1]);
        assert(length>0 && (size_t)length<sizeof sidecar);
        FILE *fixture=fopen(sidecar,"wb");
        assert(fixture!=NULL && fwrite(a,1,n,fixture)==n && fclose(fixture)==0);
    }
    puts("Capability C ABI: request-free, deterministic, bounded ownership and metadata only.");
}

static void check_picture_jigsaw(int argc, char **argv) {
    const char *identity="\"schemaVersion\":1,\"family\":\"pictureJigsaw\",\"recipeVersion\":1,\"difficulty\":\"easy\",\"seed\":\"42\"";
    char request[4096], move[256], sidecar[4096];
    uint32_t n=0,m=0,needed=0;
    memset(a,0xA5,sizeof a);memset(b,0xA5,sizeof b);
    int length=snprintf(request,sizeof request,"{%s,\"operation\":\"generate\"}",identity);
    assert(length>0 && (size_t)length<sizeof request);
    const uint8_t *input=(const uint8_t*)request;
    assert(picture_jigsaw_wire_v1_handle(input,(uint32_t)length,a,65536,&n)==0 && a[n]==0xA5);
    assert(contains(a,n,"\"rows\":4")&&contains(a,n,"\"columns\":4")&&
           contains(a,n,"\"placements\":[]")&&!contains(a,n,"\"solution\""));
    uint8_t guard=0x7f;
    assert(picture_jigsaw_wire_v1_handle(input,(uint32_t)length,&guard,1,&needed)==PUZZLE_WIRE_V1_INSUFFICIENT_CAPACITY);
    assert(guard==0x7f && needed==n);
    // Only public visual metadata is inspected. First piece crop position
    // and initial display turn stand in for a player's image/shape matching.
    const uint8_t *piece=find_text(a,n,"\"id\":0,\"imageOrigin\":{\"x\":");
    const uint8_t *turn=find_text(a,n,"\"initialQuarterTurns\":");
    assert(piece && turn);
    a[n]=0;
    int x=-1,y=-1,quarter=-1;
    assert(sscanf((const char*)piece,"%d,\"y\":%d",&x,&y)==2);
    assert(sscanf((const char*)turn,"%d",&quarter)==1);
    assert(x>=0&&x<=3000&&y>=0&&y<=3000&&x%1000==0&&y%1000==0&&quarter>=0&&quarter<4);
    length=snprintf(move,sizeof move,"{\"pieceID\":0,\"cell\":%d,\"quarterTurns\":%d}",
                    y/1000*4+x/1000,(4-quarter)%4);
    assert(length>0 && (size_t)length<sizeof move);
    if(argc==2) {
        length=snprintf(sidecar,sizeof sidecar,"%s.picture-jigsaw",argv[1]);
        assert(length>0&&(size_t)length<sizeof sidecar);
        FILE *f=fopen(sidecar,"wb");assert(f&&fwrite(a,1,n,f)==n&&fclose(f)==0);
    }
    length=snprintf(request,sizeof request,"{%s,\"operation\":\"place\",\"placements\":[],\"placement\":%s}",identity,move);
    assert(length>0&&(size_t)length<sizeof request);
    assert(picture_jigsaw_wire_v1_handle(input,(uint32_t)length,b,65536,&m)==0 && b[m]==0xA5);
    assert(contains(b,m,"\"canUndo\":true")&&!contains(b,m,"\"error\""));
    if(argc==2) {
        length=snprintf(sidecar,sizeof sidecar,"%s.picture-jigsaw.place",argv[1]);
        assert(length>0&&(size_t)length<sizeof sidecar);
        FILE *f=fopen(sidecar,"wb");assert(f&&fwrite(b,1,m,f)==m&&fclose(f)==0);
    }
    length=snprintf(request,sizeof request,"{%s,\"operation\":\"undo\",\"placements\":[%s]}",identity,move);
    assert(length>0&&(size_t)length<sizeof request);
    memset(b,0xA5,sizeof b);
    assert(picture_jigsaw_wire_v1_handle(input,(uint32_t)length,b,65536,&m)==0&&m==n&&memcmp(a,b,n)==0&&b[m]==0xA5);
    length=snprintf(request,sizeof request,"{%s,\"operation\":\"presentation\",\"placements\":[%s],\"selection\":{\"pieceID\":1,\"quarterTurns\":2}}",identity,move);
    assert(length>0&&(size_t)length<sizeof request);
    memset(b,0xA5,sizeof b);
    assert(picture_jigsaw_wire_v1_handle(input,(uint32_t)length,b,65536,&m)==0&&b[m]==0xA5);
    assert(contains(b,m,"\"pictureWidth\":4000")&&contains(b,m,"\"sourceToScene\":")&&contains(b,m,"\"clipOutline\":")&&!contains(b,m,"\"error\""));
    assert(picture_jigsaw_wire_v1_handle(input,(uint32_t)length,&guard,1,&needed)==PUZZLE_WIRE_V1_INSUFFICIENT_CAPACITY&&needed==m&&guard==0x7f);
    if(argc==2) {
        length=snprintf(sidecar,sizeof sidecar,"%s.picture-jigsaw.scene",argv[1]);
        assert(length>0&&(size_t)length<sizeof sidecar);
        FILE *f=fopen(sidecar,"wb");assert(f&&fwrite(b,1,m,f)==m&&fclose(f)==0);
    }
    assert(picture_jigsaw_wire_v1_handle(NULL,UINT32_MAX,b,65536,&m)==0&&contains(b,m,"\"error\":\"requestTooLarge\""));
    assert(picture_jigsaw_wire_v1_handle(NULL,1,b,65536,&m)==PUZZLE_WIRE_V1_INVALID_ARGUMENTS&&m==0);
    puts("Picture-piece jigsaw C ABI: true crop, rotation placement, exact undo and bounded ownership.");
}

static void clue_sidecar(int argc, char **argv, const char *suffix, const uint8_t *data, uint32_t n) {
    if (argc != 2) return;
    char path[4096];
    int length = snprintf(path, sizeof path, "%s.clue-loop.%s", argv[1], suffix);
    assert(length > 0 && (size_t)length < sizeof path);
    FILE *f = fopen(path, "wb");
    assert(f && fwrite(data, 1, n, f) == n && fclose(f) == 0);
}
static void check_clue_loop(int argc, char **argv) {
    const char *identity = "\"schemaVersion\":1,\"family\":\"clueLoopFence\",\"recipeVersion\":1,\"difficulty\":\"beginner\",\"seed\":\"42\"";
    char request[CLUE_LOOP_FENCE_WIRE_V1_MAX_REQUEST_BYTES+1];
    uint32_t n=0,m=0,needed=0;
    memset(a,0xA5,sizeof a);memset(b,0xA5,sizeof b);
    int length=snprintf(request,sizeof request,"{%s,\"operation\":\"generate\"}",identity);
    assert(length>0&&(size_t)length<sizeof request);
    assert(clue_loop_fence_wire_v1_handle((uint8_t*)request,(uint32_t)length,a,65536,&n)==0&&a[n]==0xA5);
    assert(contains(a,n,"\"rows\":3")&&contains(a,n,"\"history\":[]")&&!contains(a,n,"\"solution\"")&&!contains(a,n,"\"error\""));
    clue_sidecar(argc,argv,"generate",a,n);
    uint8_t guard=0x7f;
    assert(clue_loop_fence_wire_v1_handle((uint8_t*)request,(uint32_t)length,&guard,1,&needed)==PUZZLE_WIRE_V1_INSUFFICIENT_CAPACITY&&needed==n&&guard==0x7f);
    assert(practice_wire_v2_handle((uint8_t*)request,(uint32_t)length,b,65536,&m)==0&&contains(b,m,"\"error\""));

    length=snprintf(request,sizeof request,"{%s,\"operation\":\"mark\",\"history\":[],\"input\":[23,1]}",identity);
    assert(length>0&&(size_t)length<sizeof request);
    assert(clue_loop_fence_wire_v1_handle((uint8_t*)request,(uint32_t)length,b,65536,&m)==0&&b[m]==0xA5);
    assert(contains(b,m,"\"history\":[[23,1]]")&&contains(b,m,"\"canUndo\":true"));
    clue_sidecar(argc,argv,"mark",b,m);
    length=snprintf(request,sizeof request,"{%s,\"operation\":\"undo\",\"history\":[[23,1]]}",identity);
    assert(length>0&&(size_t)length<sizeof request);
    memset(b,0xA5,sizeof b);
    assert(clue_loop_fence_wire_v1_handle((uint8_t*)request,(uint32_t)length,b,65536,&m)==0&&m==n&&memcmp(a,b,n)==0&&b[m]==0xA5);

    /* The actual 4096-action history fits the dedicated max and far exceeds
       the old contract. Pad with valid JSON whitespace to exact byte max. */
    length=snprintf(request,sizeof request,"{%s,\"operation\":\"open\",\"history\":[",identity);
    assert(length>0&&(size_t)length<sizeof request);
    size_t cursor=(size_t)length;
    for(int i=0;i<4096;i++) {
        length=snprintf(request+cursor,sizeof request-cursor,"%s[23,%d]",i?",":"",i%2?0:1);
        assert(length>0&&(size_t)length<sizeof request-cursor);
        cursor+=(size_t)length;
    }
    assert(cursor+2<sizeof request);request[cursor++]=']';request[cursor++]='}';
    assert(cursor>28000&&cursor<CLUE_LOOP_FENCE_WIRE_V1_MAX_REQUEST_BYTES);
    memset(request+cursor,' ',CLUE_LOOP_FENCE_WIRE_V1_MAX_REQUEST_BYTES-cursor);
    memset(b,0xA5,sizeof b);
    assert(clue_loop_fence_wire_v1_handle((uint8_t*)request,CLUE_LOOP_FENCE_WIRE_V1_MAX_REQUEST_BYTES,b,65536,&m)==0&&b[m]==0xA5);
    assert(m>30000&&contains(b,m,"\"editableEdgeIDs\":[]")&&!contains(b,m,"\"error\""));
    clue_sidecar(argc,argv,"full",b,m);
    assert(clue_loop_fence_wire_v1_handle((uint8_t*)request,CLUE_LOOP_FENCE_WIRE_V1_MAX_REQUEST_BYTES,NULL,0,&needed)==PUZZLE_WIRE_V1_INSUFFICIENT_CAPACITY&&needed==m);
    guard=0x7f;
    assert(clue_loop_fence_wire_v1_handle((uint8_t*)request,CLUE_LOOP_FENCE_WIRE_V1_MAX_REQUEST_BYTES,&guard,1,&needed)==PUZZLE_WIRE_V1_INSUFFICIENT_CAPACITY&&needed==m&&guard==0x7f);
    assert(practice_wire_v1_handle(NULL,CLUE_LOOP_FENCE_WIRE_V1_MAX_REQUEST_BYTES,b,65536,&m)==0&&contains(b,m,"\"error\":\"requestTooLarge\""));
    assert(practice_wire_v2_handle(NULL,CLUE_LOOP_FENCE_WIRE_V1_MAX_REQUEST_BYTES,b,65536,&m)==0&&contains(b,m,"\"error\":\"requestTooLarge\""));
    assert(practice_check_v1_handle(NULL,CLUE_LOOP_FENCE_WIRE_V1_MAX_REQUEST_BYTES,b,65536,&m)==0&&contains(b,m,"\"error\":\"requestTooLarge\""));
    assert(picture_jigsaw_wire_v1_handle(NULL,CLUE_LOOP_FENCE_WIRE_V1_MAX_REQUEST_BYTES,b,65536,&m)==0&&contains(b,m,"\"error\":\"requestTooLarge\""));
    assert(clue_loop_fence_wire_v1_handle(NULL,CLUE_LOOP_FENCE_WIRE_V1_MAX_REQUEST_BYTES+1,b,65536,&m)==0&&contains(b,m,"\"error\":\"requestTooLarge\""));
    assert(clue_loop_fence_wire_v1_handle(NULL,1,b,65536,&m)==PUZZLE_WIRE_V1_INVALID_ARGUMENTS&&m==0);
    assert(clue_loop_fence_wire_v1_handle(NULL,0,b,65536,NULL)==PUZZLE_WIRE_V1_INVALID_ARGUMENTS);
    puts("Clue-loop C ABI: actual 4096-action history, exact 32KiB bound, independent output, old bounds intact.");
}


static void bridge_sidecar(int argc, char **argv, const char *suffix, const uint8_t *data, uint32_t n) {
    if (argc != 2) return;
    char path[4096];
    int length = snprintf(path, sizeof path, "%s.bridge-network.%s", argv[1], suffix);
    assert(length > 0 && (size_t)length < sizeof path);
    FILE *f = fopen(path, "wb");
    assert(f && fwrite(data, 1, n, f) == n && fclose(f) == 0);
}
static void check_bridge_network(int argc, char **argv) {
    const char *bands[]={"beginner","easy"};
    const char *solutions[]={"[[0,1],[1,2],[2,1],[3,1],[4,1],[6,2],[7,1]]",
                             "[[0,2],[1,1],[2,1],[3,1],[4,1],[5,1],[6,2],[7,1],[9,1]]"};
    char identity[256], request[BRIDGE_NETWORK_WIRE_V1_MAX_REQUEST_BYTES+1], suffix[40];
    uint32_t n=0,m=0,needed=0;
    for (int i=0;i<2;i++) {
        int length=snprintf(identity,sizeof identity,"\"schemaVersion\":1,\"family\":\"bridgeNetwork\",\"recipeVersion\":1,\"difficulty\":\"%s\",\"seed\":\"42\"",bands[i]);
        assert(length>0&&(size_t)length<sizeof identity);
        length=snprintf(request,sizeof request,"{%s,\"operation\":\"generate\"}",identity);
        assert(length>0&&(size_t)length<sizeof request);
        memset(a,0xA5,sizeof a);
        assert(bridge_network_wire_v1_handle((uint8_t*)request,(uint32_t)length,a,65536,&n)==0&&a[n]==0xA5);
        assert(contains(a,n,"\"size\":5")&&contains(a,n,"\"history\":[]")&&contains(a,n,"\"islands\":")&&contains(a,n,"\"edges\":")&&!contains(a,n,"\"error\"")&&!contains(a,n,"\"solution\""));
        snprintf(suffix,sizeof suffix,"%s.generate",bands[i]);bridge_sidecar(argc,argv,suffix,a,n);
        uint8_t guard=0x7f;
        assert(bridge_network_wire_v1_handle((uint8_t*)request,(uint32_t)length,&guard,1,&needed)==PUZZLE_WIRE_V1_INSUFFICIENT_CAPACITY&&needed==n&&guard==0x7f);
        assert(bridge_network_wire_v1_handle((uint8_t*)request,(uint32_t)length,NULL,0,&needed)==PUZZLE_WIRE_V1_INSUFFICIENT_CAPACITY&&needed==n);
        assert(practice_wire_v2_handle((uint8_t*)request,(uint32_t)length,b,65536,&m)==0&&contains(b,m,"\"error\""));
        length=snprintf(request,sizeof request,"{%s,\"operation\":\"setCount\",\"history\":[],\"input\":[0,2]}",identity);
        assert(length>0&&(size_t)length<sizeof request);
        memset(b,0xA5,sizeof b);
        assert(bridge_network_wire_v1_handle((uint8_t*)request,(uint32_t)length,b,65536,&m)==0&&b[m]==0xA5);
        assert(contains(b,m,"\"history\":[[0,2]]")&&contains(b,m,"\"canUndo\":true"));
        snprintf(suffix,sizeof suffix,"%s.set",bands[i]);bridge_sidecar(argc,argv,suffix,b,m);
        length=snprintf(request,sizeof request,"{%s,\"operation\":\"undo\",\"history\":[[0,2]]}",identity);
        assert(length>0&&(size_t)length<sizeof request);
        assert(bridge_network_wire_v1_handle((uint8_t*)request,(uint32_t)length,b,65536,&m)==0&&m==n&&memcmp(a,b,n)==0);
        length=snprintf(request,sizeof request,"{%s,\"operation\":\"open\",\"history\":%s}",identity,solutions[i]);
        assert(length>0&&(size_t)length<sizeof request);
        memset(b,0xA5,sizeof b);
        assert(bridge_network_wire_v1_handle((uint8_t*)request,(uint32_t)length,b,65536,&m)==0&&b[m]==0xA5);
        assert(contains(b,m,"\"solved\":true")&&contains(b,m,"\"islandConflicts\":[]"));
        snprintf(suffix,sizeof suffix,"%s.terminal",bands[i]);bridge_sidecar(argc,argv,suffix,b,m);
        length=snprintf(request,sizeof request,"{%s,\"operation\":\"restart\",\"history\":%s}",identity,solutions[i]);
        assert(length>0&&(size_t)length<sizeof request);
        assert(bridge_network_wire_v1_handle((uint8_t*)request,(uint32_t)length,b,65536,&m)==0&&m==n&&memcmp(a,b,n)==0);
    }
    int length=snprintf(request,sizeof request,"{\"schemaVersion\":1,\"family\":\"bridgeNetwork\",\"recipeVersion\":1,\"difficulty\":\"easy\",\"seed\":\"18446744073709551615\",\"operation\":\"generate\"}");
    assert(length>0&&(size_t)length<sizeof request);
    assert(bridge_network_wire_v1_handle((uint8_t*)request,(uint32_t)length,b,65536,&m)==0&&contains(b,m,"\"seed\":\"18446744073709551615\"")&&!contains(b,m,"\"error\""));
    bridge_sidecar(argc,argv,"max",b,m);
    /* Actual 4096 accepted actions on edge 0 of the pinned Easy board.
       The padded request is exactly the dedicated 32KiB limit. */
    length=snprintf(request,sizeof request,"{%s,\"operation\":\"open\",\"history\":[",identity);
    assert(length>0&&(size_t)length<sizeof request);
    size_t cursor=(size_t)length;
    for(int i=0;i<4096;i++) {
        length=snprintf(request+cursor,sizeof request-cursor,"%s[0,%d]",i?",":"",i%2?0:2);
        assert(length>0&&(size_t)length<sizeof request-cursor);
        cursor+=(size_t)length;
    }
    assert(cursor+2<sizeof request);request[cursor++]=']';request[cursor++]='}';
    assert(cursor>24000&&cursor<BRIDGE_NETWORK_WIRE_V1_MAX_REQUEST_BYTES);
    memset(request+cursor,' ',BRIDGE_NETWORK_WIRE_V1_MAX_REQUEST_BYTES-cursor);
    memset(b,0xA5,sizeof b);
    assert(bridge_network_wire_v1_handle((uint8_t*)request,BRIDGE_NETWORK_WIRE_V1_MAX_REQUEST_BYTES,b,65536,&m)==0&&b[m]==0xA5);
    assert(m>24000&&contains(b,m,"\"legalCounts\":[[],[],[],[],[],[],[],[],[],[]]")&&!contains(b,m,"\"error\""));
    bridge_sidecar(argc,argv,"full",b,m);
    uint8_t guard=0x7f;
    assert(bridge_network_wire_v1_handle((uint8_t*)request,BRIDGE_NETWORK_WIRE_V1_MAX_REQUEST_BYTES,NULL,0,&needed)==PUZZLE_WIRE_V1_INSUFFICIENT_CAPACITY&&needed==m);
    assert(bridge_network_wire_v1_handle((uint8_t*)request,BRIDGE_NETWORK_WIRE_V1_MAX_REQUEST_BYTES,&guard,1,&needed)==PUZZLE_WIRE_V1_INSUFFICIENT_CAPACITY&&needed==m&&guard==0x7f);
    assert(practice_wire_v1_handle(NULL,BRIDGE_NETWORK_WIRE_V1_MAX_REQUEST_BYTES,b,65536,&m)==0&&contains(b,m,"\"error\":\"requestTooLarge\""));
    assert(practice_wire_v2_handle(NULL,BRIDGE_NETWORK_WIRE_V1_MAX_REQUEST_BYTES,b,65536,&m)==0&&contains(b,m,"\"error\":\"requestTooLarge\""));
    assert(practice_check_v1_handle(NULL,BRIDGE_NETWORK_WIRE_V1_MAX_REQUEST_BYTES,b,65536,&m)==0&&contains(b,m,"\"error\":\"requestTooLarge\""));
    assert(picture_jigsaw_wire_v1_handle(NULL,BRIDGE_NETWORK_WIRE_V1_MAX_REQUEST_BYTES,b,65536,&m)==0&&contains(b,m,"\"error\":\"requestTooLarge\""));
    assert(bridge_network_wire_v1_handle(NULL,BRIDGE_NETWORK_WIRE_V1_MAX_REQUEST_BYTES+1,b,65536,&m)==0&&contains(b,m,"\"error\":\"requestTooLarge\""));
    bridge_sidecar(argc,argv,"oversized",b,m);
    assert(bridge_network_wire_v1_handle(NULL,1,b,65536,&m)==PUZZLE_WIRE_V1_INVALID_ARGUMENTS&&m==0);
    assert(bridge_network_wire_v1_handle(NULL,0,b,65536,NULL)==PUZZLE_WIRE_V1_INVALID_ARGUMENTS);
    assert(bridge_network_wire_v1_handle(NULL,0,NULL,1,&m)==PUZZLE_WIRE_V1_INVALID_ARGUMENTS&&m==0);
    assert(bridge_network_wire_v1_handle(NULL,0,b,65536,&m)==0&&contains(b,m,"\"error\":\"invalidRequest\""));
    bridge_sidecar(argc,argv,"empty",b,m);
    puts("Bridge Network C ABI: both seeded terminal boards, exact 32KiB history, independent output, old bounds intact.");
}

int main(int argc,char **argv) {
    check_capabilities(argc,argv);
    check_picture_jigsaw(argc,argv);
    check_clue_loop(argc,argv);
    check_bridge_network(argc,argv);
    const char *request="{\"schemaVersion\":1,\"operation\":\"generate\",\"family\":\"huntGraph\",\"recipeVersion\":1,\"difficulty\":\"beginner\",\"seed\":\"18446744073709551615\"}";
    uint32_t n=0,m=0;
    memset(a,0xA5,sizeof a);memset(b,0xA5,sizeof b);
    assert(practice_wire_v1_handle((const uint8_t*)request,(uint32_t)strlen(request),
      a,PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES,&n)==PUZZLE_WIRE_V1_OK);
    assert(n>0 && n<=PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES && a[n]==0xA5);
    assert(contains(a,n,"\"seed\":\"18446744073709551615\""));
    assert(contains(a,n,"\"hunt\":") && !contains(a,n,"\"board\":"));
    assert(practice_wire_v1_handle((const uint8_t*)request,(uint32_t)strlen(request),
      b,PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES,&m)==PUZZLE_WIRE_V1_OK);
    assert(n==m && memcmp(a,b,n)==0 && b[m]==0xA5);
    uint8_t guarded=0x7f;
    assert(practice_wire_v1_handle((const uint8_t*)request,(uint32_t)strlen(request),&guarded,1,&m)
      ==PUZZLE_WIRE_V1_INSUFFICIENT_CAPACITY);
    assert(m==n && guarded==0x7f);
    assert(practice_wire_v1_handle(NULL,UINT32_MAX,b,PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES,&m)==0);
    assert(contains(b,m,"\"error\":\"requestTooLarge\""));
    assert(practice_wire_v1_handle(NULL,1,b,PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES,&m)==PUZZLE_WIRE_V1_INVALID_ARGUMENTS && m==0);
    // Contract separation: a practice request must never be treated as a legacy board.
    assert(puzzle_wire_v1_handle((const uint8_t*)request,(uint32_t)strlen(request),
      b,PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES,&m)==0);
    assert(contains(b,m,"\"error\":\"invalidRequest\""));
    if(argc==2){
        FILE *fixture=fopen(argv[1],"wb");
        assert(fixture != NULL);
        assert(fwrite(a,1,n,fixture)==n);
        assert(fclose(fixture)==0);
    } else assert(argc==1);
    // Additional ABI has the same all-or-nothing buffer contract but
    // independent family/schema. Production generation never exposes answers.
    const char *v2="{\"schemaVersion\":2,\"operation\":\"generate\",\"family\":\"magicSquare\",\"recipeVersion\":2,\"difficulty\":\"beginner\",\"seed\":\"12345\"}";
    memset(a,0xA5,sizeof a);memset(b,0xA5,sizeof b);
    assert(practice_wire_v2_handle((const uint8_t*)v2,(uint32_t)strlen(v2),
      a,PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES,&n)==PUZZLE_WIRE_V1_OK);
    assert(n>0 && n<=PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES && a[n]==0xA5);
    assert(contains(a,n,"\"numeric\":") && contains(a,n,"\"schemaVersion\":2"));
    assert(!contains(a,n,"\"solution\"") && !contains(a,n,"\"error\""));
    assert(practice_wire_v2_handle((const uint8_t*)v2,(uint32_t)strlen(v2),
      b,PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES,&m)==PUZZLE_WIRE_V1_OK);
    assert(n==m && memcmp(a,b,n)==0 && b[m]==0xA5);
    guarded=0x7f;
    assert(practice_wire_v2_handle((const uint8_t*)v2,(uint32_t)strlen(v2),&guarded,1,&m)
      ==PUZZLE_WIRE_V1_INSUFFICIENT_CAPACITY);
    assert(m==n && guarded==0x7f);
    assert(practice_wire_v2_handle(NULL,UINT32_MAX,b,PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES,&m)==0);
    assert(contains(b,m,"\"error\":\"requestTooLarge\""));
    assert(practice_wire_v2_handle(NULL,1,b,PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES,&m)==PUZZLE_WIRE_V1_INVALID_ARGUMENTS && m==0);
    assert(practice_wire_v2_handle((const uint8_t*)request,(uint32_t)strlen(request),b,
      PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES,&m)==0 && contains(b,m,"\"error\":\"invalidRequest\""));
    assert(practice_wire_v1_handle((const uint8_t*)v2,(uint32_t)strlen(v2),b,
      PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES,&m)==0 && contains(b,m,"\"error\":\"invalidRequest\""));
    if(argc==2){
        char sidecar[4096];
        int length=snprintf(sidecar,sizeof sidecar,"%s.v2",argv[1]);
        assert(length>0 && (size_t)length<sizeof sidecar);
        FILE *fixture=fopen(sidecar,"wb");
        assert(fixture != NULL);
        assert(fwrite(a,1,n,fixture)==n);
        assert(fclose(fixture)==0);
    }
    // Additive Sudoku V2: the actual 9×9 board returns only givens and
    // region geometry. Replay exact accepted seed and initial entries.
    const char *sudoku="{\"schemaVersion\":2,\"operation\":\"generate\",\"family\":\"sudoku\",\"recipeVersion\":2,\"difficulty\":\"beginner\",\"seed\":\"1\"}";
    memset(a,0xA5,sizeof a);memset(b,0xA5,sizeof b);
    assert(practice_wire_v2_handle((const uint8_t*)sudoku,(uint32_t)strlen(sudoku),a,
      PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES,&n)==PUZZLE_WIRE_V1_OK);
    assert(n>0 && n<=PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES && a[n]==0xA5);
    assert(contains(a,n,"\"family\":\"sudoku\"") && contains(a,n,"\"size\":9") &&
      contains(a,n,"\"regions\":[") && !contains(a,n,"\"solution\"") && !contains(a,n,"\"error\""));
    const uint8_t *seed=find_text(a,n,"\"seed\":\"");
    const uint8_t *givens=find_text(a,n,"\"givens\":");
    assert(seed!=NULL && givens!=NULL && givens<a+n && *givens=='[');
    const uint8_t *seed_end=memchr(seed,'"',(size_t)(a+n-seed));
    const uint8_t *givens_end=memchr(givens,']',(size_t)(a+n-givens));
    assert(seed_end!=NULL && seed_end>seed && seed_end-seed<=20 && givens_end!=NULL);
    char evaluate[4096];
    int evaluation_length=snprintf(evaluate,sizeof evaluate,
      "{\"schemaVersion\":2,\"operation\":\"evaluate\",\"family\":\"sudoku\",\"recipeVersion\":2,\"difficulty\":\"beginner\",\"seed\":\"%.*s\",\"entries\":%.*s}",
      (int)(seed_end-seed),(const char*)seed,(int)(givens_end-givens+1),(const char*)givens);
    assert(evaluation_length>0 && (size_t)evaluation_length<sizeof evaluate);
    assert(practice_wire_v2_handle((const uint8_t*)evaluate,(uint32_t)evaluation_length,b,
      PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES,&m)==PUZZLE_WIRE_V1_OK);
    assert(n==m && memcmp(a,b,n)==0 && b[m]==0xA5);
    guarded=0x7f;
    assert(practice_wire_v2_handle((const uint8_t*)sudoku,(uint32_t)strlen(sudoku),&guarded,1,&m)
      ==PUZZLE_WIRE_V1_INSUFFICIENT_CAPACITY && m==n && guarded==0x7f);
    const char *bad_sudoku="{\"schemaVersion\":2,\"operation\":\"evaluate\",\"family\":\"sudoku\",\"recipeVersion\":2,\"difficulty\":\"beginner\",\"seed\":\"1\",\"entries\":[1]}";
    assert(practice_wire_v2_handle((const uint8_t*)bad_sudoku,(uint32_t)strlen(bad_sudoku),b,
      PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES,&m)==PUZZLE_WIRE_V1_OK &&
      contains(b,m,"\"error\":\"invalidInput\"") && !contains(b,m,"\"numeric\""));
    if(argc==2){
        char sidecar[4096];
        int length=snprintf(sidecar,sizeof sidecar,"%s.sudoku",argv[1]);
        assert(length>0 && (size_t)length<sizeof sidecar);
        FILE *fixture=fopen(sidecar,"wb");
        assert(fixture!=NULL);
        assert(fwrite(a,1,n,fixture)==n);
        assert(fclose(fixture)==0);
    }
    // Additive Latin Square uses both actual on-demand calibrated bands;
    // no answer, target or region is exposed. Replay only visible inputs.
    const char *latin_bands[]={"beginner","easy"};
    for(size_t i=0;i<sizeof latin_bands/sizeof latin_bands[0];i++){
        char latin[4096];
        int latin_len=snprintf(latin,sizeof latin,
            "{\"schemaVersion\":2,\"operation\":\"generate\",\"family\":\"latinSquare\",\"recipeVersion\":2,\"difficulty\":\"%s\",\"seed\":\"42\"}",
            latin_bands[i]);
        assert(latin_len>0 && (size_t)latin_len<sizeof latin);
        memset(a,0xA5,sizeof a);memset(b,0xA5,sizeof b);
        assert(practice_wire_v2_handle((const uint8_t*)latin,(uint32_t)latin_len,a,
          PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES,&n)==PUZZLE_WIRE_V1_OK);
        assert(n>0 && n<=PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES && a[n]==0xA5);
        assert(contains(a,n,"\"family\":\"latinSquare\"") && contains(a,n,"\"numeric\":") &&
          !contains(a,n,"\"solution\"") && !contains(a,n,"\"target\"") && !contains(a,n,"\"regions\"") &&
          !contains(a,n,"\"error\""));
        seed=find_text(a,n,"\"seed\":\"");givens=find_text(a,n,"\"givens\":");
        assert(seed!=NULL && givens!=NULL && givens<a+n && *givens=='[');
        seed_end=memchr(seed,'"',(size_t)(a+n-seed));
        givens_end=memchr(givens,']',(size_t)(a+n-givens));
        assert(seed_end!=NULL && seed_end>seed && seed_end-seed<=20 && givens_end!=NULL);
        evaluation_length=snprintf(evaluate,sizeof evaluate,
          "{\"schemaVersion\":2,\"operation\":\"evaluate\",\"family\":\"latinSquare\",\"recipeVersion\":2,\"difficulty\":\"%s\",\"seed\":\"%.*s\",\"entries\":%.*s}",
          latin_bands[i],(int)(seed_end-seed),(const char*)seed,(int)(givens_end-givens+1),(const char*)givens);
        assert(evaluation_length>0 && (size_t)evaluation_length<sizeof evaluate);
        assert(practice_wire_v2_handle((const uint8_t*)evaluate,(uint32_t)evaluation_length,b,
          PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES,&m)==PUZZLE_WIRE_V1_OK);
        assert(n==m && memcmp(a,b,n)==0 && b[m]==0xA5);
        guarded=0x7f;
        assert(practice_wire_v2_handle((const uint8_t*)latin,(uint32_t)latin_len,&guarded,1,&m)
          ==PUZZLE_WIRE_V1_INSUFFICIENT_CAPACITY && m==n && guarded==0x7f);
        assert(practice_wire_v1_handle((const uint8_t*)latin,(uint32_t)latin_len,b,
          PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES,&m)==PUZZLE_WIRE_V1_OK && contains(b,m,"\"error\":\"invalidRequest\""));
        if(argc==2){
            char sidecar[4096];
            int length=snprintf(sidecar,sizeof sidecar,"%s.latin.%s",argv[1],latin_bands[i]);
            assert(length>0 && (size_t)length<sizeof sidecar);
            FILE *fixture=fopen(sidecar,"wb");
            assert(fixture!=NULL);assert(fwrite(a,1,n,fixture)==n);assert(fclose(fixture)==0);
        }
    }
    const char *bad_latin="{\"schemaVersion\":2,\"operation\":\"evaluate\",\"family\":\"latinSquare\",\"recipeVersion\":2,\"difficulty\":\"beginner\",\"seed\":\"42\",\"entries\":[1]}";
    assert(practice_wire_v2_handle((const uint8_t*)bad_latin,(uint32_t)strlen(bad_latin),b,
      PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES,&m)==PUZZLE_WIRE_V1_OK &&
      contains(b,m,"\"error\":\"invalidInput\"") && !contains(b,m,"\"numeric\""));
    puts("Latin Square V2 C ABI: two actual calibrated bands, answer-free replay, shape and buffer proof passed.");
    // Additive Binary Puzzle uses both actual on-demand calibrated bands;
    // no answer, target or region is exposed. Replay only visible inputs.
    const char *binary_bands[]={"beginner","medium"};
    for(size_t i=0;i<sizeof binary_bands/sizeof binary_bands[0];i++){
        char binary[4096];
        int binary_len=snprintf(binary,sizeof binary,
            "{\"schemaVersion\":2,\"operation\":\"generate\",\"family\":\"binaryPuzzle\",\"recipeVersion\":2,\"difficulty\":\"%s\",\"seed\":\"314\"}",
            binary_bands[i]);
        assert(binary_len>0 && (size_t)binary_len<sizeof binary);
        memset(a,0xA5,sizeof a);memset(b,0xA5,sizeof b);
        assert(practice_wire_v2_handle((const uint8_t*)binary,(uint32_t)binary_len,a,
          PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES,&n)==PUZZLE_WIRE_V1_OK);
        assert(n>0 && n<=PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES && a[n]==0xA5);
        assert(contains(a,n,"\"family\":\"binaryPuzzle\"") && contains(a,n,"\"numeric\":") && contains(a,n,"\"symbols\":[0,1]") &&
          !contains(a,n,"\"solution\"") && !contains(a,n,"\"target\"") && !contains(a,n,"\"regions\"") &&
          !contains(a,n,"\"error\""));
        seed=find_text(a,n,"\"seed\":\"");givens=find_text(a,n,"\"givens\":");
        assert(seed!=NULL && givens!=NULL && givens<a+n && *givens=='[');
        seed_end=memchr(seed,'"',(size_t)(a+n-seed));
        givens_end=memchr(givens,']',(size_t)(a+n-givens));
        assert(seed_end!=NULL && seed_end>seed && seed_end-seed<=20 && givens_end!=NULL);
        evaluation_length=snprintf(evaluate,sizeof evaluate,
          "{\"schemaVersion\":2,\"operation\":\"evaluate\",\"family\":\"binaryPuzzle\",\"recipeVersion\":2,\"difficulty\":\"%s\",\"seed\":\"%.*s\",\"entries\":%.*s}",
          binary_bands[i],(int)(seed_end-seed),(const char*)seed,(int)(givens_end-givens+1),(const char*)givens);
        assert(evaluation_length>0 && (size_t)evaluation_length<sizeof evaluate);
        assert(practice_wire_v2_handle((const uint8_t*)evaluate,(uint32_t)evaluation_length,b,
          PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES,&m)==PUZZLE_WIRE_V1_OK);
        assert(n==m && memcmp(a,b,n)==0 && b[m]==0xA5);
        guarded=0x7f;
        assert(practice_wire_v2_handle((const uint8_t*)binary,(uint32_t)binary_len,&guarded,1,&m)
          ==PUZZLE_WIRE_V1_INSUFFICIENT_CAPACITY && m==n && guarded==0x7f);
        assert(practice_wire_v1_handle((const uint8_t*)binary,(uint32_t)binary_len,b,
          PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES,&m)==PUZZLE_WIRE_V1_OK && contains(b,m,"\"error\":\"invalidRequest\""));
        if(argc==2){
            char sidecar[4096];
            int length=snprintf(sidecar,sizeof sidecar,"%s.binary.%s",argv[1],binary_bands[i]);
            assert(length>0 && (size_t)length<sizeof sidecar);
            FILE *fixture=fopen(sidecar,"wb");
            assert(fixture!=NULL);assert(fwrite(a,1,n,fixture)==n);assert(fclose(fixture)==0);
        }
    }
    const char *bad_binary="{\"schemaVersion\":2,\"operation\":\"evaluate\",\"family\":\"binaryPuzzle\",\"recipeVersion\":2,\"difficulty\":\"beginner\",\"seed\":\"314\",\"entries\":[1]}";
    assert(practice_wire_v2_handle((const uint8_t*)bad_binary,(uint32_t)strlen(bad_binary),b,
      PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES,&m)==PUZZLE_WIRE_V1_OK &&
      contains(b,m,"\"error\":\"invalidInput\"") && !contains(b,m,"\"numeric\""));
    puts("Binary Puzzle V2 C ABI: two actual calibrated bands, answer-free replay, shape and buffer proof passed.");
    // Additive Futoshiki uses both actual on-demand calibrated bands;
    // only engine-owned directional signs are added. Replay only visible inputs.
    const char *futoshiki_bands[]={"beginner","easy"};
    for(size_t i=0;i<sizeof futoshiki_bands/sizeof futoshiki_bands[0];i++){
        char futoshiki[4096];
        int futoshiki_len=0;
        int found=0;
        // Deterministic bounded roots, not asserted pre-measured witnesses.
        for(unsigned root=1;root<=8;root++){
            futoshiki_len=snprintf(futoshiki,sizeof futoshiki,
                "{\"schemaVersion\":2,\"operation\":\"generate\",\"family\":\"futoshiki\",\"recipeVersion\":2,\"difficulty\":\"%s\",\"seed\":\"%u\"}",
                futoshiki_bands[i],root);
            assert(futoshiki_len>0 && (size_t)futoshiki_len<sizeof futoshiki);
            memset(a,0xA5,sizeof a);memset(b,0xA5,sizeof b);
            assert(practice_wire_v2_handle((const uint8_t*)futoshiki,(uint32_t)futoshiki_len,a,
              PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES,&n)==PUZZLE_WIRE_V1_OK);
            if(contains(a,n,"\"error\":\"unavailable\""))continue;
            found=1;break;
        }
        assert(found);
        assert(n>0 && n<=PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES && a[n]==0xA5);
        assert(contains(a,n,"\"family\":\"futoshiki\"") && contains(a,n,"\"numeric\":") && contains(a,n,"\"inequalities\":[{") && contains(a,n,"\"less\":") && contains(a,n,"\"greater\":") &&
          !contains(a,n,"\"solution\"") && !contains(a,n,"\"target\"") && !contains(a,n,"\"regions\"") &&
          !contains(a,n,"\"error\""));
        seed=find_text(a,n,"\"seed\":\"");givens=find_text(a,n,"\"givens\":");
        assert(seed!=NULL && givens!=NULL && givens<a+n && *givens=='[');
        seed_end=memchr(seed,'"',(size_t)(a+n-seed));
        givens_end=memchr(givens,']',(size_t)(a+n-givens));
        assert(seed_end!=NULL && seed_end>seed && seed_end-seed<=20 && givens_end!=NULL);
        evaluation_length=snprintf(evaluate,sizeof evaluate,
          "{\"schemaVersion\":2,\"operation\":\"evaluate\",\"family\":\"futoshiki\",\"recipeVersion\":2,\"difficulty\":\"%s\",\"seed\":\"%.*s\",\"entries\":%.*s}",
          futoshiki_bands[i],(int)(seed_end-seed),(const char*)seed,(int)(givens_end-givens+1),(const char*)givens);
        assert(evaluation_length>0 && (size_t)evaluation_length<sizeof evaluate);
        assert(practice_wire_v2_handle((const uint8_t*)evaluate,(uint32_t)evaluation_length,b,
          PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES,&m)==PUZZLE_WIRE_V1_OK);
        assert(n==m && memcmp(a,b,n)==0 && b[m]==0xA5);
        guarded=0x7f;
        assert(practice_wire_v2_handle((const uint8_t*)futoshiki,(uint32_t)futoshiki_len,&guarded,1,&m)
          ==PUZZLE_WIRE_V1_INSUFFICIENT_CAPACITY && m==n && guarded==0x7f);
        assert(practice_wire_v1_handle((const uint8_t*)futoshiki,(uint32_t)futoshiki_len,b,
          PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES,&m)==PUZZLE_WIRE_V1_OK && contains(b,m,"\"error\":\"invalidRequest\""));
        if(argc==2){
            char sidecar[4096];
            int length=snprintf(sidecar,sizeof sidecar,"%s.futoshiki.%s",argv[1],futoshiki_bands[i]);
            assert(length>0 && (size_t)length<sizeof sidecar);
            FILE *fixture=fopen(sidecar,"wb");
            assert(fixture!=NULL);assert(fwrite(a,1,n,fixture)==n);assert(fclose(fixture)==0);
        }
    }
    const char *bad_futoshiki="{\"schemaVersion\":2,\"operation\":\"evaluate\",\"family\":\"futoshiki\",\"recipeVersion\":2,\"difficulty\":\"beginner\",\"seed\":\"314\",\"entries\":[1]}";
    assert(practice_wire_v2_handle((const uint8_t*)bad_futoshiki,(uint32_t)strlen(bad_futoshiki),b,
      PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES,&m)==PUZZLE_WIRE_V1_OK &&
      contains(b,m,"\"error\":\"invalidInput\"") && !contains(b,m,"\"numeric\""));
    puts("Futoshiki V2 C ABI: two actual calibrated bands, answer-free replay, shape and buffer proof passed.");
    // Additive Skyscrapers uses both actual on-demand calibrated bands;
    // only engine-owned paired visibility clues are added. Replay only visible inputs.
    const char *skyscrapers_bands[]={"beginner","easy","easy","easy"};
    const unsigned skyscrapers_roots[]={1,1,23,26};
    const unsigned skyscrapers_sizes[]={4,4,6,7};
    for(size_t i=0;i<sizeof skyscrapers_bands/sizeof skyscrapers_bands[0];i++){
        char skyscrapers[4096];
        // Exact observed roots cover every measured band/geometry.
        int skyscrapers_len=snprintf(skyscrapers,sizeof skyscrapers,
            "{\"schemaVersion\":2,\"operation\":\"generate\",\"family\":\"skyscrapers\",\"recipeVersion\":2,\"difficulty\":\"%s\",\"seed\":\"%u\"}",
            skyscrapers_bands[i],skyscrapers_roots[i]);
        assert(skyscrapers_len>0 && (size_t)skyscrapers_len<sizeof skyscrapers);
        memset(a,0xA5,sizeof a);memset(b,0xA5,sizeof b);
        assert(practice_wire_v2_handle((const uint8_t*)skyscrapers,(uint32_t)skyscrapers_len,a,
          PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES,&n)==PUZZLE_WIRE_V1_OK);
        char size_field[40];
        int size_length=snprintf(size_field,sizeof size_field,"\"size\":%u",skyscrapers_sizes[i]);
        assert(size_length>0 && (size_t)size_length<sizeof size_field && contains(a,n,size_field));
        assert(n>0 && n<=PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES && a[n]==0xA5);
        assert(contains(a,n,"\"family\":\"skyscrapers\"") && contains(a,n,"\"numeric\":") && contains(a,n,"\"rowClues\":[[") && contains(a,n,"\"columnClues\":[[") && !contains(a,n,"\"inequalities\"") &&
          !contains(a,n,"\"solution\"") && !contains(a,n,"\"target\"") && !contains(a,n,"\"regions\"") &&
          !contains(a,n,"\"error\""));
        seed=find_text(a,n,"\"seed\":\"");givens=find_text(a,n,"\"givens\":");
        assert(seed!=NULL && givens!=NULL && givens<a+n && *givens=='[');
        seed_end=memchr(seed,'"',(size_t)(a+n-seed));
        givens_end=memchr(givens,']',(size_t)(a+n-givens));
        assert(seed_end!=NULL && seed_end>seed && seed_end-seed<=20 && givens_end!=NULL);
        evaluation_length=snprintf(evaluate,sizeof evaluate,
          "{\"schemaVersion\":2,\"operation\":\"evaluate\",\"family\":\"skyscrapers\",\"recipeVersion\":2,\"difficulty\":\"%s\",\"seed\":\"%.*s\",\"entries\":%.*s}",
          skyscrapers_bands[i],(int)(seed_end-seed),(const char*)seed,(int)(givens_end-givens+1),(const char*)givens);
        assert(evaluation_length>0 && (size_t)evaluation_length<sizeof evaluate);
        assert(practice_wire_v2_handle((const uint8_t*)evaluate,(uint32_t)evaluation_length,b,
          PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES,&m)==PUZZLE_WIRE_V1_OK);
        assert(n==m && memcmp(a,b,n)==0 && b[m]==0xA5);
        guarded=0x7f;
        assert(practice_wire_v2_handle((const uint8_t*)skyscrapers,(uint32_t)skyscrapers_len,&guarded,1,&m)
          ==PUZZLE_WIRE_V1_INSUFFICIENT_CAPACITY && m==n && guarded==0x7f);
        assert(practice_wire_v1_handle((const uint8_t*)skyscrapers,(uint32_t)skyscrapers_len,b,
          PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES,&m)==PUZZLE_WIRE_V1_OK && contains(b,m,"\"error\":\"invalidRequest\""));
        if(argc==2){
            char sidecar[4096];
            int length=snprintf(sidecar,sizeof sidecar,"%s.skyscrapers.%s.%u",argv[1],skyscrapers_bands[i],skyscrapers_roots[i]);
            assert(length>0 && (size_t)length<sizeof sidecar);
            FILE *fixture=fopen(sidecar,"wb");
            assert(fixture!=NULL);assert(fwrite(a,1,n,fixture)==n);assert(fclose(fixture)==0);
        }
    }
    const char *bad_skyscrapers="{\"schemaVersion\":2,\"operation\":\"evaluate\",\"family\":\"skyscrapers\",\"recipeVersion\":2,\"difficulty\":\"beginner\",\"seed\":\"314\",\"entries\":[1]}";
    assert(practice_wire_v2_handle((const uint8_t*)bad_skyscrapers,(uint32_t)strlen(bad_skyscrapers),b,
      PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES,&m)==PUZZLE_WIRE_V1_OK &&
      contains(b,m,"\"error\":\"invalidInput\"") && !contains(b,m,"\"numeric\""));
    puts("Skyscrapers V2 C ABI: two actual calibrated bands, answer-free replay, shape and buffer proof passed.");
    // Additive Dots uses both actual on-demand calibrated bands;
    // only engine-owned adjacent-dot geometry are added. Replay only visible inputs.
    const char *dots_bands[]={"beginner","beginner","easy","easy","easy","easy"};
    const unsigned dots_roots[]={1,3,1,10,23,66};
    const unsigned dots_sizes[]={4,5,6,7,5,4};
    for(size_t i=0;i<sizeof dots_bands/sizeof dots_bands[0];i++){
        char dots[4096];
        // Both calibrated transport bands, using the measured fixed root.
        int dots_len=snprintf(dots,sizeof dots,
            "{\"schemaVersion\":2,\"operation\":\"generate\",\"family\":\"dots\",\"recipeVersion\":2,\"difficulty\":\"%s\",\"seed\":\"%u\"}",
            dots_bands[i],dots_roots[i]);
        assert(dots_len>0 && (size_t)dots_len<sizeof dots);
        memset(a,0xA5,sizeof a);memset(b,0xA5,sizeof b);
        assert(practice_wire_v2_handle((const uint8_t*)dots,(uint32_t)dots_len,a,
          PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES,&n)==PUZZLE_WIRE_V1_OK);
        char size_field[40];
        int size_length=snprintf(size_field,sizeof size_field,"\"size\":%u",dots_sizes[i]);
        assert(size_length>0 && (size_t)size_length<sizeof size_field && contains(a,n,size_field));
        assert(n>0 && n<=PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES && a[n]==0xA5);
        assert(contains(a,n,"\"family\":\"dots\"") && contains(a,n,"\"numeric\":") && contains(a,n,"\"dotLayout\":[") && !contains(a,n,"\"rowClues\"") && !contains(a,n,"\"columnClues\"") && !contains(a,n,"\"inequalities\"") &&
          !contains(a,n,"\"solution\"") && !contains(a,n,"\"target\"") && !contains(a,n,"\"regions\"") &&
          !contains(a,n,"\"error\""));
        seed=find_text(a,n,"\"seed\":\"");givens=find_text(a,n,"\"givens\":");
        assert(seed!=NULL && givens!=NULL && givens<a+n && *givens=='[');
        seed_end=memchr(seed,'"',(size_t)(a+n-seed));
        givens_end=memchr(givens,']',(size_t)(a+n-givens));
        assert(seed_end!=NULL && seed_end>seed && seed_end-seed<=20 && givens_end!=NULL);
        evaluation_length=snprintf(evaluate,sizeof evaluate,
          "{\"schemaVersion\":2,\"operation\":\"evaluate\",\"family\":\"dots\",\"recipeVersion\":2,\"difficulty\":\"%s\",\"seed\":\"%.*s\",\"entries\":%.*s}",
          dots_bands[i],(int)(seed_end-seed),(const char*)seed,(int)(givens_end-givens+1),(const char*)givens);
        assert(evaluation_length>0 && (size_t)evaluation_length<sizeof evaluate);
        assert(practice_wire_v2_handle((const uint8_t*)evaluate,(uint32_t)evaluation_length,b,
          PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES,&m)==PUZZLE_WIRE_V1_OK);
        assert(n==m && memcmp(a,b,n)==0 && b[m]==0xA5);
        guarded=0x7f;
        assert(practice_wire_v2_handle((const uint8_t*)dots,(uint32_t)dots_len,&guarded,1,&m)
          ==PUZZLE_WIRE_V1_INSUFFICIENT_CAPACITY && m==n && guarded==0x7f);
        assert(practice_wire_v1_handle((const uint8_t*)dots,(uint32_t)dots_len,b,
          PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES,&m)==PUZZLE_WIRE_V1_OK && contains(b,m,"\"error\":\"invalidRequest\""));
        if(argc==2){
            char sidecar[4096];
            int length=snprintf(sidecar,sizeof sidecar,"%s.dots.%s.%u",argv[1],dots_bands[i],dots_roots[i]);
            assert(length>0 && (size_t)length<sizeof sidecar);
            FILE *fixture=fopen(sidecar,"wb");
            assert(fixture!=NULL);assert(fwrite(a,1,n,fixture)==n);assert(fclose(fixture)==0);
        }
    }
    const char *bad_dots="{\"schemaVersion\":2,\"operation\":\"evaluate\",\"family\":\"dots\",\"recipeVersion\":2,\"difficulty\":\"beginner\",\"seed\":\"314\",\"entries\":[1]}";
    assert(practice_wire_v2_handle((const uint8_t*)bad_dots,(uint32_t)strlen(bad_dots),b,
      PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES,&m)==PUZZLE_WIRE_V1_OK &&
      contains(b,m,"\"error\":\"invalidInput\"") && !contains(b,m,"\"numeric\""));
    puts("Dots V2 C ABI: two actual calibrated bands, answer-free replay, shape and buffer proof passed.");
    // Additive Jigsaw Sudoku uses both actual on-demand calibrated bands;
    // only engine-owned irregular region geometry is returned. Replay only visible inputs.
    const char *jigsawSudoku_bands[]={"beginner","easy","easy","easy"};
    const unsigned jigsawSudoku_roots[]={1,1,9,37};
    const unsigned jigsawSudoku_sizes[]={6,6,7,8};
    for(size_t i=0;i<sizeof jigsawSudoku_bands/sizeof jigsawSudoku_bands[0];i++){
        char jigsawSudoku[4096];
        // Both calibrated transport bands, using the measured fixed root.
        int jigsawSudoku_len=snprintf(jigsawSudoku,sizeof jigsawSudoku,
            "{\"schemaVersion\":2,\"operation\":\"generate\",\"family\":\"jigsawSudoku\",\"recipeVersion\":2,\"difficulty\":\"%s\",\"seed\":\"%u\"}",
            jigsawSudoku_bands[i],jigsawSudoku_roots[i]);
        assert(jigsawSudoku_len>0 && (size_t)jigsawSudoku_len<sizeof jigsawSudoku);
        memset(a,0xA5,sizeof a);memset(b,0xA5,sizeof b);
        assert(practice_wire_v2_handle((const uint8_t*)jigsawSudoku,(uint32_t)jigsawSudoku_len,a,
          PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES,&n)==PUZZLE_WIRE_V1_OK);
        char size_field[40];
        int size_length=snprintf(size_field,sizeof size_field,"\"size\":%u",jigsawSudoku_sizes[i]);
        assert(size_length>0 && (size_t)size_length<sizeof size_field && contains(a,n,size_field));
        assert(n>0 && n<=PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES && a[n]==0xA5);
        assert(contains(a,n,"\"family\":\"jigsawSudoku\"") && contains(a,n,"\"numeric\":") && contains(a,n,"\"regions\":[") && !contains(a,n,"\"rowClues\"") && !contains(a,n,"\"columnClues\"") && !contains(a,n,"\"inequalities\"") &&
          !contains(a,n,"\"solution\"") && !contains(a,n,"\"target\"") && !contains(a,n,"\"dotLayout\"") &&
          !contains(a,n,"\"error\""));
        seed=find_text(a,n,"\"seed\":\"");givens=find_text(a,n,"\"givens\":");
        assert(seed!=NULL && givens!=NULL && givens<a+n && *givens=='[');
        seed_end=memchr(seed,'"',(size_t)(a+n-seed));
        givens_end=memchr(givens,']',(size_t)(a+n-givens));
        assert(seed_end!=NULL && seed_end>seed && seed_end-seed<=20 && givens_end!=NULL);
        evaluation_length=snprintf(evaluate,sizeof evaluate,
          "{\"schemaVersion\":2,\"operation\":\"evaluate\",\"family\":\"jigsawSudoku\",\"recipeVersion\":2,\"difficulty\":\"%s\",\"seed\":\"%.*s\",\"entries\":%.*s}",
          jigsawSudoku_bands[i],(int)(seed_end-seed),(const char*)seed,(int)(givens_end-givens+1),(const char*)givens);
        assert(evaluation_length>0 && (size_t)evaluation_length<sizeof evaluate);
        assert(practice_wire_v2_handle((const uint8_t*)evaluate,(uint32_t)evaluation_length,b,
          PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES,&m)==PUZZLE_WIRE_V1_OK);
        assert(n==m && memcmp(a,b,n)==0 && b[m]==0xA5);
        guarded=0x7f;
        assert(practice_wire_v2_handle((const uint8_t*)jigsawSudoku,(uint32_t)jigsawSudoku_len,&guarded,1,&m)
          ==PUZZLE_WIRE_V1_INSUFFICIENT_CAPACITY && m==n && guarded==0x7f);
        assert(practice_wire_v1_handle((const uint8_t*)jigsawSudoku,(uint32_t)jigsawSudoku_len,b,
          PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES,&m)==PUZZLE_WIRE_V1_OK && contains(b,m,"\"error\":\"invalidRequest\""));
        if(argc==2){
            char sidecar[4096];
            int length=snprintf(sidecar,sizeof sidecar,"%s.jigsawSudoku.%s.%u",argv[1],jigsawSudoku_bands[i],jigsawSudoku_roots[i]);
            assert(length>0 && (size_t)length<sizeof sidecar);
            FILE *fixture=fopen(sidecar,"wb");
            assert(fixture!=NULL);assert(fwrite(a,1,n,fixture)==n);assert(fclose(fixture)==0);
        }
    }
    const char *bad_jigsawSudoku="{\"schemaVersion\":2,\"operation\":\"evaluate\",\"family\":\"jigsawSudoku\",\"recipeVersion\":2,\"difficulty\":\"beginner\",\"seed\":\"314\",\"entries\":[1]}";
    assert(practice_wire_v2_handle((const uint8_t*)bad_jigsawSudoku,(uint32_t)strlen(bad_jigsawSudoku),b,
      PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES,&m)==PUZZLE_WIRE_V1_OK &&
      contains(b,m,"\"error\":\"invalidInput\"") && !contains(b,m,"\"numeric\""));
    puts("Jigsaw Sudoku V2 C ABI: two actual calibrated bands, answer-free replay, shape and buffer proof passed.");
    // Additive Sum Cages uses both actual on-demand calibrated bands;
    // only engine-owned boxes and public sum-cage clues are returned. Replay only visible inputs.
    const char *sumCages_bands[]={"beginner","easy","easy"};
    const unsigned sumCages_roots[]={1,1,25};
    const unsigned sumCages_sizes[]={6,6,9};
    for(size_t i=0;i<sizeof sumCages_bands/sizeof sumCages_bands[0];i++){
        char sumCages[4096];
        // Both calibrated transport bands, using the measured fixed root.
        int sumCages_len=snprintf(sumCages,sizeof sumCages,
            "{\"schemaVersion\":2,\"operation\":\"generate\",\"family\":\"sumCages\",\"recipeVersion\":2,\"difficulty\":\"%s\",\"seed\":\"%u\"}",
            sumCages_bands[i],sumCages_roots[i]);
        assert(sumCages_len>0 && (size_t)sumCages_len<sizeof sumCages);
        memset(a,0xA5,sizeof a);memset(b,0xA5,sizeof b);
        assert(practice_wire_v2_handle((const uint8_t*)sumCages,(uint32_t)sumCages_len,a,
          PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES,&n)==PUZZLE_WIRE_V1_OK);
        char size_field[40];
        int size_length=snprintf(size_field,sizeof size_field,"\"size\":%u",sumCages_sizes[i]);
        assert(size_length>0 && (size_t)size_length<sizeof size_field && contains(a,n,size_field));
        assert(n>0 && n<=PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES && a[n]==0xA5);
        assert(contains(a,n,"\"family\":\"sumCages\"") && contains(a,n,"\"numeric\":") && contains(a,n,"\"regions\":[") && !contains(a,n,"\"rowClues\"") && !contains(a,n,"\"columnClues\"") && !contains(a,n,"\"inequalities\"") &&
          !contains(a,n,"\"solution\"") && contains(a,n,"\"cages\":[") && contains(a,n,"\"target\":") && contains(a,n,"\"operation\":\"add\"") && !contains(a,n,"\"dotLayout\"") &&
          !contains(a,n,"\"error\""));
        seed=find_text(a,n,"\"seed\":\"");givens=find_text(a,n,"\"givens\":");
        assert(seed!=NULL && givens!=NULL && givens<a+n && *givens=='[');
        seed_end=memchr(seed,'"',(size_t)(a+n-seed));
        givens_end=memchr(givens,']',(size_t)(a+n-givens));
        assert(seed_end!=NULL && seed_end>seed && seed_end-seed<=20 && givens_end!=NULL);
        evaluation_length=snprintf(evaluate,sizeof evaluate,
          "{\"schemaVersion\":2,\"operation\":\"evaluate\",\"family\":\"sumCages\",\"recipeVersion\":2,\"difficulty\":\"%s\",\"seed\":\"%.*s\",\"entries\":%.*s}",
          sumCages_bands[i],(int)(seed_end-seed),(const char*)seed,(int)(givens_end-givens+1),(const char*)givens);
        assert(evaluation_length>0 && (size_t)evaluation_length<sizeof evaluate);
        assert(practice_wire_v2_handle((const uint8_t*)evaluate,(uint32_t)evaluation_length,b,
          PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES,&m)==PUZZLE_WIRE_V1_OK);
        assert(n==m && memcmp(a,b,n)==0 && b[m]==0xA5);
        guarded=0x7f;
        assert(practice_wire_v2_handle((const uint8_t*)sumCages,(uint32_t)sumCages_len,&guarded,1,&m)
          ==PUZZLE_WIRE_V1_INSUFFICIENT_CAPACITY && m==n && guarded==0x7f);
        assert(practice_wire_v1_handle((const uint8_t*)sumCages,(uint32_t)sumCages_len,b,
          PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES,&m)==PUZZLE_WIRE_V1_OK && contains(b,m,"\"error\":\"invalidRequest\""));
        if(argc==2){
            char sidecar[4096];
            int length=snprintf(sidecar,sizeof sidecar,"%s.sumCages.%s.%u",argv[1],sumCages_bands[i],sumCages_roots[i]);
            assert(length>0 && (size_t)length<sizeof sidecar);
            FILE *fixture=fopen(sidecar,"wb");
            assert(fixture!=NULL);assert(fwrite(a,1,n,fixture)==n);assert(fclose(fixture)==0);
        }
    }
    const char *bad_sumCages="{\"schemaVersion\":2,\"operation\":\"evaluate\",\"family\":\"sumCages\",\"recipeVersion\":2,\"difficulty\":\"beginner\",\"seed\":\"314\",\"entries\":[1]}";
    assert(practice_wire_v2_handle((const uint8_t*)bad_sumCages,(uint32_t)strlen(bad_sumCages),b,
      PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES,&m)==PUZZLE_WIRE_V1_OK &&
      contains(b,m,"\"error\":\"invalidInput\"") && !contains(b,m,"\"numeric\""));
    puts("Sum Cages V2 C ABI: two actual calibrated bands, answer-free replay, shape and buffer proof passed.");
    const char *cageMath_bands[]={"beginner","easy","easy","easy","easy","easy","easy","easy","easy","easy"};
    const unsigned cageMath_roots[]={1,1,25,42,597,3,9,10,15,26};
    const char *cageMath_accepted[]={"1","1","748012510176087423","42","597","770891538066463109","9","10","15","26"};
    for(size_t i=0;i<sizeof cageMath_bands/sizeof cageMath_bands[0];i++){
        char cageMath[4096];
        // Both calibrated transport bands, using the measured fixed root.
        int cageMath_len=snprintf(cageMath,sizeof cageMath,
            "{\"schemaVersion\":2,\"operation\":\"generate\",\"family\":\"cageMath\",\"recipeVersion\":2,\"difficulty\":\"%s\",\"seed\":\"%u\"}",
            cageMath_bands[i],cageMath_roots[i]);
        assert(cageMath_len>0 && (size_t)cageMath_len<sizeof cageMath);
        memset(a,0xA5,sizeof a);memset(b,0xA5,sizeof b);
        assert(practice_wire_v2_handle((const uint8_t*)cageMath,(uint32_t)cageMath_len,a,
          PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES,&n)==PUZZLE_WIRE_V1_OK);
        assert(n>0 && n<=PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES && a[n]==0xA5);
        assert(contains(a,n,"\"family\":\"cageMath\"") && contains(a,n,"\"numeric\":") && !contains(a,n,"\"regions\"") && !contains(a,n,"\"rowClues\"") && !contains(a,n,"\"columnClues\"") && !contains(a,n,"\"inequalities\"") &&
          !contains(a,n,"\"solution\"") && contains(a,n,"\"cages\":[") && contains(a,n,"\"target\":") && contains(a,n,"\"operation\":\"add\"") && !contains(a,n,"\"dotLayout\"") &&
          !contains(a,n,"\"error\""));
        seed=find_text(a,n,"\"seed\":\"");givens=find_text(a,n,"\"givens\":");
        assert(seed!=NULL && givens!=NULL && givens<a+n && *givens=='[');
        seed_end=memchr(seed,'"',(size_t)(a+n-seed));
        givens_end=memchr(givens,']',(size_t)(a+n-givens));
        assert(seed_end!=NULL && seed_end>seed && seed_end-seed<=20 && givens_end!=NULL);
        assert((size_t)(seed_end-seed)==strlen(cageMath_accepted[i]) && memcmp(seed,cageMath_accepted[i],strlen(cageMath_accepted[i]))==0);
        evaluation_length=snprintf(evaluate,sizeof evaluate,
          "{\"schemaVersion\":2,\"operation\":\"evaluate\",\"family\":\"cageMath\",\"recipeVersion\":2,\"difficulty\":\"%s\",\"seed\":\"%.*s\",\"entries\":%.*s}",
          cageMath_bands[i],(int)(seed_end-seed),(const char*)seed,(int)(givens_end-givens+1),(const char*)givens);
        assert(evaluation_length>0 && (size_t)evaluation_length<sizeof evaluate);
        assert(practice_wire_v2_handle((const uint8_t*)evaluate,(uint32_t)evaluation_length,b,
          PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES,&m)==PUZZLE_WIRE_V1_OK);
        assert(n==m && memcmp(a,b,n)==0 && b[m]==0xA5);
        if(cageMath_roots[i]==25){
            evaluation_length=snprintf(evaluate,sizeof evaluate,
              "{\"schemaVersion\":2,\"operation\":\"evaluate\",\"family\":\"cageMath\",\"recipeVersion\":2,\"difficulty\":\"easy\",\"seed\":\"25\",\"entries\":%.*s}",
              (int)(givens_end-givens+1),(const char*)givens);
            assert(evaluation_length>0 && (size_t)evaluation_length<sizeof evaluate);
            assert(practice_wire_v2_handle((const uint8_t*)evaluate,(uint32_t)evaluation_length,b,
              PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES,&m)==PUZZLE_WIRE_V1_OK && contains(b,m,"\"error\":\"unavailable\""));
        }
        guarded=0x7f;
        assert(practice_wire_v2_handle((const uint8_t*)cageMath,(uint32_t)cageMath_len,&guarded,1,&m)
          ==PUZZLE_WIRE_V1_INSUFFICIENT_CAPACITY && m==n && guarded==0x7f);
        assert(practice_wire_v1_handle((const uint8_t*)cageMath,(uint32_t)cageMath_len,b,
          PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES,&m)==PUZZLE_WIRE_V1_OK && contains(b,m,"\"error\":\"invalidRequest\""));
        if(argc==2){
            char sidecar[4096];
            int length=snprintf(sidecar,sizeof sidecar,"%s.cageMath.%s.%u",argv[1],cageMath_bands[i],cageMath_roots[i]);
            assert(length>0 && (size_t)length<sizeof sidecar);
            FILE *fixture=fopen(sidecar,"wb");
            assert(fixture!=NULL);assert(fwrite(a,1,n,fixture)==n);assert(fclose(fixture)==0);
        }
    }
    const char *bad_cageMath="{\"schemaVersion\":2,\"operation\":\"evaluate\",\"family\":\"cageMath\",\"recipeVersion\":2,\"difficulty\":\"beginner\",\"seed\":\"314\",\"entries\":[1]}";
    assert(practice_wire_v2_handle((const uint8_t*)bad_cageMath,(uint32_t)strlen(bad_cageMath),b,
      PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES,&m)==PUZZLE_WIRE_V1_OK &&
      contains(b,m,"\"error\":\"invalidInput\"") && !contains(b,m,"\"numeric\""));
    puts("Cage Math V2 C ABI: calibrated arithmetic cages, answer-free replay, shape and buffer proof passed.");
    check_cage_math(argc,argv,"beginner","1",4,"");
    check_cage_math(argc,argv,"easy","10",7,".solar7");
    const char *numberPyramid_bands[]={"beginner","easy"};
    const unsigned numberPyramid_roots[]={7,7};
    for(size_t i=0;i<sizeof numberPyramid_bands/sizeof numberPyramid_bands[0];i++){
        char numberPyramid[4096];
        // Both calibrated transport bands, using the measured fixed root.
        int numberPyramid_len=snprintf(numberPyramid,sizeof numberPyramid,
            "{\"schemaVersion\":2,\"operation\":\"generate\",\"family\":\"numberPyramid\",\"recipeVersion\":1,\"difficulty\":\"%s\",\"seed\":\"%u\"}",
            numberPyramid_bands[i],numberPyramid_roots[i]);
        assert(numberPyramid_len>0 && (size_t)numberPyramid_len<sizeof numberPyramid);
        memset(a,0xA5,sizeof a);memset(b,0xA5,sizeof b);
        assert(practice_wire_v2_handle((const uint8_t*)numberPyramid,(uint32_t)numberPyramid_len,a,
          PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES,&n)==PUZZLE_WIRE_V1_OK);
        assert(n>0 && n<=PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES && a[n]==0xA5);
        assert(contains(a,n,"\"family\":\"numberPyramid\"") && contains(a,n,"\"pyramid\":") &&
          contains(a,n,"\"rows\":5") && contains(a,n,"\"maximumValue\":144") && contains(a,n,"\"sums\":[") &&
          !contains(a,n,"\"numeric\"") && !contains(a,n,"\"solution\"") && !contains(a,n,"\"error\""));
        seed=find_text(a,n,"\"seed\":\"");givens=find_text(a,n,"\"givens\":");
        assert(seed!=NULL && givens!=NULL && givens<a+n && *givens=='[');
        seed_end=memchr(seed,'"',(size_t)(a+n-seed));
        givens_end=memchr(givens,']',(size_t)(a+n-givens));
        assert(seed_end!=NULL && seed_end>seed && seed_end-seed<=20 && givens_end!=NULL);
        evaluation_length=snprintf(evaluate,sizeof evaluate,
          "{\"schemaVersion\":2,\"operation\":\"evaluate\",\"family\":\"numberPyramid\",\"recipeVersion\":1,\"difficulty\":\"%s\",\"seed\":\"%.*s\",\"entries\":%.*s}",
          numberPyramid_bands[i],(int)(seed_end-seed),(const char*)seed,(int)(givens_end-givens+1),(const char*)givens);
        assert(evaluation_length>0 && (size_t)evaluation_length<sizeof evaluate);
        assert(practice_wire_v2_handle((const uint8_t*)evaluate,(uint32_t)evaluation_length,b,
          PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES,&m)==PUZZLE_WIRE_V1_OK);
        assert(n==m && memcmp(a,b,n)==0 && b[m]==0xA5);
        guarded=0x7f;
        assert(practice_wire_v2_handle((const uint8_t*)numberPyramid,(uint32_t)numberPyramid_len,&guarded,1,&m)
          ==PUZZLE_WIRE_V1_INSUFFICIENT_CAPACITY && m==n && guarded==0x7f);
        assert(practice_wire_v1_handle((const uint8_t*)numberPyramid,(uint32_t)numberPyramid_len,b,
          PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES,&m)==PUZZLE_WIRE_V1_OK && contains(b,m,"\"error\":\"invalidRequest\""));
        if(argc==2){
            char sidecar[4096];
            int length=snprintf(sidecar,sizeof sidecar,"%s.numberPyramid.%s.%u",argv[1],numberPyramid_bands[i],numberPyramid_roots[i]);
            assert(length>0 && (size_t)length<sizeof sidecar);
            FILE *fixture=fopen(sidecar,"wb");
            assert(fixture!=NULL);assert(fwrite(a,1,n,fixture)==n);assert(fclose(fixture)==0);
        }
    }
    const char *bad_numberPyramid="{\"schemaVersion\":2,\"operation\":\"evaluate\",\"family\":\"numberPyramid\",\"recipeVersion\":1,\"difficulty\":\"beginner\",\"seed\":\"314\",\"entries\":[1]}";
    assert(practice_wire_v2_handle((const uint8_t*)bad_numberPyramid,(uint32_t)strlen(bad_numberPyramid),b,
      PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES,&m)==PUZZLE_WIRE_V1_OK &&
      contains(b,m,"\"error\":\"invalidInput\"") && !contains(b,m,"\"pyramid\""));
    puts("Number Pyramid V2 C ABI: two actual calibrated bands, answer-free replay, shape and buffer proof passed.");
    // Traditional capture tactics: engine-owned draw geometry and typed hop history.
    const char *leap_families[]={"pretwa","dashGuti","terhuchu"};
    const char *leap_bands[]={"beginner","easy","medium"};
    for(size_t f=0;f<sizeof leap_families/sizeof leap_families[0];f++) for(size_t i=0;i<sizeof leap_bands/sizeof leap_bands[0];i++){
        char leap[4096];
        int leap_len=snprintf(leap,sizeof leap,
            "{\"schemaVersion\":2,\"operation\":\"generate\",\"family\":\"%s\",\"recipeVersion\":1,\"difficulty\":\"%s\",\"seed\":\"42\"}",
            leap_families[f],leap_bands[i]);
        assert(leap_len>0 && (size_t)leap_len<sizeof leap);
        memset(a,0xA5,sizeof a);memset(b,0xA5,sizeof b);
        assert(practice_wire_v2_handle((const uint8_t*)leap,(uint32_t)leap_len,a,PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES,&n)==PUZZLE_WIRE_V1_OK);
        assert(n>0 && n<=PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES && a[n]==0xA5);
        assert(contains(a,n,"\"leap\":") && contains(a,n,"\"coordinateScale\":10000") && contains(a,n,"\"points\":[") &&
          contains(a,n,"\"legal\":[") && contains(a,n,"\"status\":\"playing\"") &&
          !contains(a,n,"\"solution\"") && !contains(a,n,"\"hint\"") && !contains(a,n,"\"error\""));
        evaluation_length=snprintf(evaluate,sizeof evaluate,
          "{\"schemaVersion\":2,\"operation\":\"evaluate\",\"family\":\"%s\",\"recipeVersion\":1,\"difficulty\":\"%s\",\"seed\":\"42\",\"moves\":[]}",
          leap_families[f],leap_bands[i]);
        assert(evaluation_length>0 && (size_t)evaluation_length<sizeof evaluate);
        assert(practice_wire_v2_handle((const uint8_t*)evaluate,(uint32_t)evaluation_length,b,PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES,&m)==PUZZLE_WIRE_V1_OK);
        assert(n==m && memcmp(a,b,n)==0 && b[m]==0xA5);
        assert(practice_wire_v1_handle((const uint8_t*)leap,(uint32_t)leap_len,b,PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES,&m)==PUZZLE_WIRE_V1_OK && contains(b,m,"\"error\":\"invalidRequest\""));
        if(argc==2){
            char sidecar[4096];int length=snprintf(sidecar,sizeof sidecar,"%s.%s.%s.42",argv[1],leap_families[f],leap_bands[i]);
            assert(length>0 && (size_t)length<sizeof sidecar);
            FILE *fixture=fopen(sidecar,"wb");assert(fixture!=NULL);assert(fwrite(a,1,n,fixture)==n);assert(fclose(fixture)==0);
        }
    }
    puts("Leap tactic V2 C ABI: nine true family-band routes, typed history, answer-free replay and C fixtures.");
    const char *regional_families[]={"tigerTrap","tigerTrap","seedCapture","seedCapture","seedCapture","ringMaze"};
    const char *regional_bands[]={"beginner","easy","beginner","easy","medium","beginner"};
    const unsigned regional_seeds[]={42,42,1,1,1,1};
    const char *regional_payloads[]={"\"tiger\":","\"tiger\":","\"seedCapture\":","\"seedCapture\":","\"seedCapture\":","\"maze\":"};
    for(size_t i=0;i<sizeof regional_families/sizeof regional_families[0];i++){
        char regional[4096];
        int length=snprintf(regional,sizeof regional,
            "{\"schemaVersion\":2,\"operation\":\"generate\",\"family\":\"%s\",\"recipeVersion\":1,\"difficulty\":\"%s\",\"seed\":\"%u\"}",
            regional_families[i],regional_bands[i],regional_seeds[i]);
        assert(length>0&&(size_t)length<sizeof regional);
        memset(a,0xA5,sizeof a);memset(b,0xA5,sizeof b);
        assert(practice_wire_v2_handle((const uint8_t*)regional,(uint32_t)length,a,PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES,&n)==PUZZLE_WIRE_V1_OK);
        assert(n>0&&a[n]==0xA5&&contains(a,n,regional_payloads[i])&&!contains(a,n,"\"solution\"")&&!contains(a,n,"\"hint\"")&&!contains(a,n,"\"error\""));
        evaluation_length=snprintf(evaluate,sizeof evaluate,
            "{\"schemaVersion\":2,\"operation\":\"evaluate\",\"family\":\"%s\",\"recipeVersion\":1,\"difficulty\":\"%s\",\"seed\":\"%u\",\"%s\":[]}",
            regional_families[i],regional_bands[i],regional_seeds[i],i<2?"moves":"inputs");
        assert(evaluation_length>0&&(size_t)evaluation_length<sizeof evaluate);
        assert(practice_wire_v2_handle((const uint8_t*)evaluate,(uint32_t)evaluation_length,b,PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES,&m)==PUZZLE_WIRE_V1_OK);
        assert(n==m&&memcmp(a,b,n)==0&&b[m]==0xA5);
        if(argc==2){
            char sidecar[4096];int side_len=snprintf(sidecar,sizeof sidecar,"%s.%s.%s.%u",argv[1],regional_families[i],regional_bands[i],regional_seeds[i]);
            assert(side_len>0&&(size_t)side_len<sizeof sidecar);
            FILE *fixture=fopen(sidecar,"wb");assert(fixture!=NULL);assert(fwrite(a,1,n,fixture)==n);assert(fclose(fixture)==0);
        }
    }
    const char *mark_families[]={"nonogram","queens","lightUp","loneNumbers","mineLogic","mineLogic"};
    const char *mark_bands[]={"beginner","beginner","easy","easy","beginner","easy"};
    for(size_t i=0;i<sizeof mark_families/sizeof mark_families[0];i++){
        char mark_request[4096];
        int length=snprintf(mark_request,sizeof mark_request,
            "{\"schemaVersion\":2,\"operation\":\"generate\",\"family\":\"%s\",\"recipeVersion\":2,\"difficulty\":\"%s\",\"seed\":\"20270102\"}",
            mark_families[i],mark_bands[i]);
        assert(length>0&&(size_t)length<sizeof mark_request);
        memset(a,0xA5,sizeof a);memset(b,0xA5,sizeof b);
        assert(practice_wire_v2_handle((const uint8_t*)mark_request,(uint32_t)length,a,PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES,&n)==PUZZLE_WIRE_V1_OK);
        assert(n>0&&a[n]==0xA5&&contains(a,n,"\"markGrid\":")&&!contains(a,n,"\"solution\"")&&!contains(a,n,"\"error\""));
        assert(practice_wire_v2_handle((const uint8_t*)mark_request,(uint32_t)length,b,PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES,&m)==PUZZLE_WIRE_V1_OK);
        assert(n==m&&memcmp(a,b,n)==0&&b[m]==0xA5);
        if(argc==2){
            char sidecar[4096];int side_len=snprintf(sidecar,sizeof sidecar,"%s.%s.%s.20270102",argv[1],mark_families[i],mark_bands[i]);
            assert(side_len>0&&(size_t)side_len<sizeof sidecar);
            FILE *fixture=fopen(sidecar,"wb");assert(fixture!=NULL);assert(fwrite(a,1,n,fixture)==n);assert(fclose(fixture)==0);
        }
    }
    puts("Six shared mark-grid C ABI witnesses: answer-free deterministic bytes.");
    const char *move_families[]={"pegSolitaire","sowing","storehouseSowing","towerOfHanoi","waterJugs","slidingTiles"};
    for(size_t i=0;i<sizeof move_families/sizeof move_families[0];i++){
        char move_request[4096];
        int length=snprintf(move_request,sizeof move_request,
            "{\"schemaVersion\":2,\"operation\":\"generate\",\"family\":\"%s\",\"recipeVersion\":2,\"difficulty\":\"beginner\",\"seed\":\"20270102\"}",move_families[i]);
        assert(length>0&&(size_t)length<sizeof move_request);
        memset(a,0xA5,sizeof a);memset(b,0xA5,sizeof b);
        assert(practice_wire_v2_handle((const uint8_t*)move_request,(uint32_t)length,a,PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES,&n)==PUZZLE_WIRE_V1_OK);
        assert(n>0&&a[n]==0xA5&&contains(a,n,"\"moveBoard\":")&&!contains(a,n,"\"solution\"")&&!contains(a,n,"\"error\""));
        assert(practice_wire_v2_handle((const uint8_t*)move_request,(uint32_t)length,b,PUZZLE_WIRE_V1_MAX_RESPONSE_BYTES,&m)==PUZZLE_WIRE_V1_OK);
        assert(n==m&&memcmp(a,b,n)==0&&b[m]==0xA5);
        if(argc==2){
            char sidecar[4096];int side_len=snprintf(sidecar,sizeof sidecar,"%s.%s.beginner.20270102",argv[1],move_families[i]);
            assert(side_len>0&&(size_t)side_len<sizeof sidecar);
            FILE *fixture=fopen(sidecar,"wb");assert(fixture!=NULL);assert(fwrite(a,1,n,fixture)==n);assert(fclose(fixture)==0);
        }
    }
    puts("Six shared move-board C ABI witnesses: answer-free deterministic bytes.");
    puts("Regional V2 C ABI: six genuine family-band routes and answer-free replay fixtures.");
    puts("Sudoku V2 C ABI: actual answer-free 9x9 geometry, accepted-seed replay, shape and buffer proof passed.");
    puts("Practice v2 C ABI: actual answer-free generation, deterministic bytes, buffers and mutual version rejection passed.");
    puts("Practice C ABI: exact deterministic bytes, UInt64, bounded response and schema separation passed.");
    return 0;
}
