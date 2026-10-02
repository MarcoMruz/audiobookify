from pathlib import Path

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


def test_a_cut_download_leaves_it_not_installed(tmp_path):
    def broken(url, destination, on_progress=None):
        raise OSError("connection reset")
    try:
        install_omni(tmp_path, list_files=lambda: FILES, download=broken)
    except OSError:
        pass
    assert not is_omni_installed(tmp_path)


def test_an_installed_voice_is_not_fetched_again(tmp_path):
    written = []
    install_omni(tmp_path, list_files=lambda: FILES, download=fake_download(written))
    install_omni(tmp_path, list_files=lambda: FILES, download=fake_download(written))
    assert len(written) == len(FILES)
