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

int main(int argc,char **argv) {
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
    puts("Practice v2 C ABI: actual answer-free generation, deterministic bytes, buffers and mutual version rejection passed.");
    puts("Practice C ABI: exact deterministic bytes, UInt64, bounded response and schema separation passed.");
    return 0;
}
