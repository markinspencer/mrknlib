from pathlib import Path
from struct import pack
import wave


def write_pcm(path, channels, rate, width, samples):
    with wave.open(path, "wb") as output:
        output.setnchannels(channels)
        output.setframerate(rate)
        output.setsampwidth(width)
        output.writeframes(samples)


if __name__ == "__main__":
    write_pcm("pcm-mono.wav", 1, 8000, 2, pack("<4h", -32768, -1, 0, 32767))
    write_pcm("pcm-stereo.wav", 2, 44100, 2, pack("<6h", -32768, 32767, -1, 0, 8192, -16384))
    write_pcm("unsupported.wav", 1, 8000, 1, bytes([0, 127, 128, 255]))
    Path("truncated.wav").write_bytes(Path("pcm-stereo.wav").read_bytes()[:-1])
    Path("invalid.wav").write_bytes(b"Invalid WAV file")
