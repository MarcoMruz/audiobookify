from pathlib import Path

import pytest

from audiobookify.omni import install_omni, is_omni_installed, omni_dir

FILES = [("config.json", 10), ("model.safetensors", 1000), ("audio_tokenizer/model.safetensors", 500)]


def fake_download(written):
    def download(url, destination, on_progress=None):
        size = dict(FILES)[url.split("/resolve/")[1].split("/", 1)[1]]
        assert Path(destination).parent.exists()
        Path(destination).write_bytes(b"x" * size)
        if on_progress:
            on_progress(size, size)
        written.append(url)
    return download


def test_the_omni_voice_is_installed_with_one_progress_over_all_files(tmp_path):
    seen, written = [], []
    install_omni(tmp_path, on_bytes=lambda done, total: seen.append((done, total)),
                 list_files=lambda: FILES, download=fake_download(written))
    assert is_omni_installed(tmp_path)
    assert seen[-1] == (1510, 1510)
    assert all(total == 1510 for _done, total in seen)
    assert (omni_dir(tmp_path) / "audio_tokenizer" / "model.safetensors").exists()


def cut_after(good_files, written):
    """Writes the first `good_files` whole, then leaves a .part behind and fails."""
    whole = fake_download(written)

    def download(url, destination, on_progress=None):
        if len(written) < good_files:
            return whole(url, destination, on_progress)
        Path(str(destination) + ".part").write_bytes(b"half")
        raise OSError("connection reset")
    return download


def test_a_cut_download_leaves_it_not_installed(tmp_path):
    written = []
    with pytest.raises(OSError):
        install_omni(tmp_path, list_files=lambda: FILES, download=cut_after(1, written))
    assert written, "the cut should come after some files were written"
    assert not is_omni_installed(tmp_path)


def test_a_cut_download_leaves_no_half_file_behind(tmp_path):
    with pytest.raises(OSError):
        install_omni(tmp_path, list_files=lambda: FILES, download=cut_after(1, []))
    assert not list(omni_dir(tmp_path).rglob("*.part"))


def test_a_retry_after_a_cut_fetches_only_the_missing_files(tmp_path):
    first = []
    with pytest.raises(OSError):
        install_omni(tmp_path, list_files=lambda: FILES, download=cut_after(2, first))
    second, seen = [], []
    install_omni(tmp_path, on_bytes=lambda done, total: seen.append((done, total)),
                 list_files=lambda: FILES, download=fake_download(second))
    assert [url.rsplit("/", 2)[-2:] for url in second] == [["audio_tokenizer", "model.safetensors"]]
    assert is_omni_installed(tmp_path)
    assert seen[-1] == (1510, 1510)


def test_a_file_of_the_wrong_size_is_fetched_again(tmp_path):
    (omni_dir(tmp_path)).mkdir(parents=True)
    (omni_dir(tmp_path) / "config.json").write_bytes(b"short")
    written = []
    install_omni(tmp_path, list_files=lambda: FILES, download=fake_download(written))
    assert len(written) == len(FILES)


def test_an_installed_voice_is_not_fetched_again(tmp_path):
    written = []
    install_omni(tmp_path, list_files=lambda: FILES, download=fake_download(written))
    install_omni(tmp_path, list_files=lambda: FILES, download=fake_download(written))
    assert len(written) == len(FILES)


def test_stop_during_the_download_leaves_it_not_installed_and_no_half_file(tmp_path):
    class Stop(Exception):
        pass

    def partway(url, destination, on_progress=None):
        Path(str(destination) + ".part").write_bytes(b"half")
        on_progress(5, 10)

    def stop(done, total):
        raise Stop()

    with pytest.raises(Stop):
        install_omni(tmp_path, on_bytes=stop, list_files=lambda: FILES, download=partway)
    assert not is_omni_installed(tmp_path)
    assert not list(omni_dir(tmp_path).rglob("*.part"))
