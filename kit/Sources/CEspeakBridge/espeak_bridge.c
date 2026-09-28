#include "espeak_bridge.h"
#include <espeak-ng/speak_lib.h>

#define CLAUSE_INTONATION_FULL_STOP 0x00000000
#define CLAUSE_INTONATION_COMMA 0x00001000
#define CLAUSE_INTONATION_QUESTION 0x00002000
#define CLAUSE_INTONATION_EXCLAMATION 0x00003000
#define CLAUSE_TYPE_CLAUSE 0x00040000
#define CLAUSE_TYPE_SENTENCE 0x00080000
#define CLAUSE_PERIOD (40 | CLAUSE_INTONATION_FULL_STOP | CLAUSE_TYPE_SENTENCE)
#define CLAUSE_COMMA (20 | CLAUSE_INTONATION_COMMA | CLAUSE_TYPE_CLAUSE)
#define CLAUSE_QUESTION (40 | CLAUSE_INTONATION_QUESTION | CLAUSE_TYPE_SENTENCE)
#define CLAUSE_EXCLAMATION (45 | CLAUSE_INTONATION_EXCLAMATION | CLAUSE_TYPE_SENTENCE)
#define CLAUSE_COLON (30 | CLAUSE_INTONATION_FULL_STOP | CLAUSE_TYPE_CLAUSE)
#define CLAUSE_SEMICOLON (30 | CLAUSE_INTONATION_COMMA | CLAUSE_TYPE_CLAUSE)

int abk_initialize(const char *data_dir) {
    // Without DONT_EXIT, espeak-ng ends the whole process on a data error.
    return espeak_Initialize(AUDIO_OUTPUT_SYNCHRONOUS, 0, data_dir,
                             espeakINITIALIZE_DONT_EXIT) < 0 ? -1 : 0;
}

int abk_set_voice(const char *voice) {
    return espeak_SetVoiceByName(voice) == EE_OK ? 0 : -1;
}

const char *abk_next_clause(const char **text, char *terminator, int *end_of_sentence) {
    if (*text == NULL) return NULL;
    int clause = 0;
    const char *phonemes = espeak_TextToPhonemesWithTerminator(
        (const void **)text, espeakCHARS_AUTO, espeakPHONEMES_IPA, &clause);
    clause &= 0x000FFFFF;
    switch (clause) {
        case CLAUSE_PERIOD: *terminator = '.'; break;
        case CLAUSE_QUESTION: *terminator = '?'; break;
        case CLAUSE_EXCLAMATION: *terminator = '!'; break;
        case CLAUSE_COMMA: *terminator = ','; break;
        case CLAUSE_COLON: *terminator = ':'; break;
        case CLAUSE_SEMICOLON: *terminator = ';'; break;
        default: *terminator = 0;
    }
    *end_of_sentence = (clause & CLAUSE_TYPE_SENTENCE) == CLAUSE_TYPE_SENTENCE;
    return phonemes;
}
