"""Plain-language errors.

Every message here is written to be shown verbatim to a non-technical reader:
what went wrong, then what to do about it. No file paths, no jargon, no
library names.
"""


class AudiobookError(Exception):
    """Base class for anything we can explain to the reader in plain words."""

    def __init__(self, message: str, suggestion: str) -> None:
        super().__init__(message)
        self.message = message
        self.suggestion = suggestion

    def __str__(self) -> str:
        return f"{self.message} {self.suggestion}"


class DrmProtectedError(AudiobookError):
    def __init__(self) -> None:
        super().__init__(
            "This book is copy-protected, so it can't be opened.",
            "Books bought from most stores are protected this way. Try a book "
            "you downloaded as a plain file, or one from your own library.",
        )


class UnreadableFileError(AudiobookError):
    def __init__(self) -> None:
        super().__init__(
            "This file looks damaged and can't be read.",
            "Try downloading or copying it again, then add it once more.",
        )


class UnsupportedFileError(AudiobookError):
    def __init__(self) -> None:
        super().__init__(
            "This kind of file can't be turned into an audiobook.",
            "Use a file ending in .epub, .pdf or .md.",
        )


class NoTextFoundError(AudiobookError):
    def __init__(self) -> None:
        super().__init__(
            "No readable words were found in this book.",
            "If it's a book made of scanned photos of pages, the pages may be "
            "too blurry to read. Try a clearer copy.",
        )


class VoiceMissingError(AudiobookError):
    def __init__(self) -> None:
        super().__init__(
            "The reading voice hasn't finished downloading yet.",
            "Connect to the internet and open the app once to finish setting "
            "it up. After that, books can be made without a connection.",
        )


class NoChaptersChosenError(AudiobookError):
    def __init__(self) -> None:
        super().__init__(
            "No chapters were chosen, so there's nothing to read.",
            "Tick at least one chapter, then try again.",
        )
