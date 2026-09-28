#ifndef ESPEAK_BRIDGE_H
#define ESPEAK_BRIDGE_H

/// 0 on success.
int abk_initialize(const char *data_dir);
/// 0 on success.
int abk_set_voice(const char *voice);
/// Phonemes (IPA) for the next clause of *text, advancing *text; NULL at the end.
/// terminator gets one of ".?!,:;" or 0; end_of_sentence gets 1 or 0.
const char *abk_next_clause(const char **text, char *terminator, int *end_of_sentence);

#endif
