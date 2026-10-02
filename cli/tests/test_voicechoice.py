from audiobookify.voicechoice import (DEFAULT_NATURAL_STEPS, EXPRESSIVE, KOKORO, NATURAL,
                                      OMNIVOICE, PIPER, QUICK, engine_for, kokoro_speed,
                                      offered, omni_speed, resolve_choice, resolve_steps)


def test_slovak_offers_natural_and_quick_and_english_adds_expressive():
    assert offered("sk") == (NATURAL, QUICK)
    assert offered("en") == (NATURAL, QUICK, EXPRESSIVE)


def test_each_choice_is_read_by_the_engine_marco_chose():
    assert engine_for(NATURAL, "sk") == OMNIVOICE
    assert engine_for(NATURAL, "en") == KOKORO
    assert engine_for(EXPRESSIVE, "en") == OMNIVOICE
    assert engine_for(QUICK, "sk") == engine_for(QUICK, "en") == PIPER


def test_an_unknown_missing_or_unoffered_choice_is_natural():
    assert resolve_choice(None, "sk") == NATURAL
    assert resolve_choice("robot", "en") == NATURAL
    assert resolve_choice(" Quick ", "sk") == QUICK
    assert resolve_choice("expressive", "sk") == NATURAL, "Slovak has no Expressive"


def test_steps_default_to_sixteen_and_refuse_nonsense():
    assert DEFAULT_NATURAL_STEPS == 16
    assert resolve_steps(None) == 16
    assert resolve_steps("32") == 32
    assert resolve_steps(0) == 16
    assert resolve_steps(500) == 64
    assert resolve_steps("many") == 16


def test_both_new_engines_keep_the_speed_presets_in_order():
    for speed in (omni_speed, kokoro_speed):
        assert speed("slower") < speed("normal") < speed("faster")
        assert speed("unknown") == speed("normal")
