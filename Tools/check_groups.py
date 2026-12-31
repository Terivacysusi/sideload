"""Inspect XML entitlement slots locally in a thin ARM64 signed IPA."""
import plistlib
import struct
import sys
import zipfile

KEY = "com.apple.security.application-groups"


def groups(binary):
    if binary[:4] != bytes.fromhex("cffaedfe"):
        raise ValueError("Expected a thin little-endian 64-bit Mach-O")
    pos = 32
    for _ in range(struct.unpack_from("<I", binary, 16)[0]):
        cmd, size = struct.unpack_from("<II", binary, pos)
        if cmd == 0x1D:
            offset = struct.unpack_from("<I", binary, pos + 8)[0]
            magic, _, count = struct.unpack_from(">III", binary, offset)
            if magic != 0xFADE0CC0:
                raise ValueError("Unsupported signature container")
            for i in range(count):
                slot, delta = struct.unpack_from(">II", binary, offset + 12 + 8*i)
                if slot == 5:
                    start = offset + delta
                    length = struct.unpack_from(">I", binary, start + 4)[0]
                    return plistlib.loads(binary[start+8:start+length].rstrip(b"\0")).get(KEY, [])
            return "No XML slot (DER not inspected)"
        pos += size
    return "No code signature"


if __name__ == "__main__":
    with zipfile.ZipFile(sys.argv[1]) as ipa:
        for path in ipa.namelist():
            if path.endswith((".app/Info.plist", ".appex/Info.plist")):
                exe = plistlib.loads(ipa.read(path))["CFBundleExecutable"]
                print(exe, groups(ipa.read(path.rsplit("/", 1)[0] + "/" + exe)))
