"""Load the real speech model in the app's native engine and transcribe a clip.

Usage: check_speech_model_native.py <libponderin_whisper.so> <model> <wav>
           <language> <expected words>

The library is packages/ponderin_whisper/src built for this computer: the same
C++ code as on Android, not the same processor. Run by speech-model.yml.
"""

import ctypes
import re
import sys


def main(arguments):
    if len(arguments) != 5:
        print(__doc__, file=sys.stderr)
        return 64
    library_path, model, wav, language, expected = arguments
    library = ctypes.CDLL(library_path)
    library.ponderin_whisper_transcribe.argtypes = [ctypes.c_char_p] * 4
    library.ponderin_whisper_transcribe.restype = ctypes.c_void_p
    library.ponderin_whisper_last_error.restype = ctypes.c_char_p
    library.ponderin_whisper_free.argtypes = [ctypes.c_void_p]

    result = library.ponderin_whisper_transcribe(
        model.encode(), wav.encode(), language.encode(), b''
    )
    if not result:
        error = library.ponderin_whisper_last_error().decode()
        print(f'Transcription failed: {error}', file=sys.stderr)
        return 1
    text = ctypes.string_at(result).decode()
    library.ponderin_whisper_free(result)
    print(f'Heard: {text}')
    words = ' '.join(re.findall(r'\w+', text.lower()))
    if expected.lower() not in words:
        print(f'Expected to hear: {expected}', file=sys.stderr)
        return 1
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
