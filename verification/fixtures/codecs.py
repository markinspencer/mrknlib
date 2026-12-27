import sys
import zlib

SAMPLES = [
    b"",
    bytes.fromhex("000100ff0000"),
    "".join(f"line {number}\n" for number in range(1, 201)).encode(),
]

streams = [bytes.fromhex(line.split()[1]) for line in sys.stdin if line.startswith("DEFLATE ")]
if len(streams) != len(SAMPLES):
    sys.exit(f"FAIL expected {len(SAMPLES)} streams, got {len(streams)}")

for stream, sample in zip(streams, SAMPLES):
    decoder = zlib.decompressobj(-15)
    data = decoder.decompress(stream)
    if data != sample or not decoder.eof or decoder.unused_data:
        sys.exit(f"FAIL Python expanded {len(stream)} bytes to {len(data)}, expected {len(sample)}")
    print(f"Python expanded {len(stream)} bytes to {len(data)}")
print("PASS DEFLATE streams")
