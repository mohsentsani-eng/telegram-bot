"""Verify packaged native code and its alignment for the selected Android ABI."""
import argparse
import struct
import zipfile

ABIS = {
    "armeabi-v7a": (40, 1, 4096),
    "arm64-v8a": (183, 2, 16384),
    "x86_64": (62, 2, 16384),
}


def check_elf(name, data, abi):
    machine, elf_class, page_size = ABIS[abi]
    is_64_bit = elf_class == 2
    header_format = "<16sHHIQQQIHHHHHH" if is_64_bit else "<16sHHIIIIIHHHHHH"
    header = struct.unpack_from(header_format, data)
    ident, _, actual_machine = header[:3]
    if ident[:6] != b"\x7fELF" + bytes((elf_class, 1)) or actual_machine != machine:
        raise ValueError(f"{name}: incorrect ELF architecture")
    loads = []
    for index in range(header[10]):
        position = header[5] + index * header[9]
        if is_64_bit:
            kind, _, offset, address, _, _, _, alignment = struct.unpack_from(
                "<IIQQQQQQ", data, position
            )
        else:
            kind, offset, address, _, _, _, _, alignment = struct.unpack_from(
                "<IIIIIIII", data, position
            )
        if kind == 1:
            loads.append(alignment)
            if alignment < page_size or (address - offset) % page_size:
                raise ValueError(f"{name}: PT_LOAD cannot map on {page_size} byte pages")
    if not loads:
        raise ValueError(f"{name}: missing PT_LOAD")
    print(f"{name}: PT_LOAD alignment {loads}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("apk")
    parser.add_argument("abi", choices=[*ABIS, "universal"])
    args = parser.parse_args()
    with zipfile.ZipFile(args.apk) as apk:
        bad = apk.testzip()
        if bad:
            raise ValueError(f"CRC check failed for {bad}")
        for name in ("apex_calm",):
            path = f"res/raw/{name}.ogg"
            if path not in apk.namelist() or not apk.read(path).startswith(b"OggS"):
                raise ValueError(f"missing offline notification sound: {name}")
        if "res/raw/apex_study_voice.ogg" in apk.namelist():
            raise ValueError("retired synthetic voice should not be bundled")
        print("PASS: offline chime packaged and retired synthetic speech removed.")
        native = [entry for entry in apk.infolist()
                  if entry.filename.startswith("lib/") and entry.filename.endswith(".so")]
        expected = set(ABIS) if args.abi == "universal" else {args.abi}
        if {entry.filename.split("/")[1] for entry in native} != expected:
            raise ValueError(f"expected packaged architectures: {expected}")
        for abi in expected:
            if f"lib/{abi}/libflutter.so" not in apk.namelist():
                raise ValueError(f"missing Flutter engine for {abi}")
        for entry in native:
            if entry.compress_type != zipfile.ZIP_DEFLATED:
                raise ValueError(f"{entry.filename}: expected an extractable compressed library")
            check_elf(entry.filename, apk.read(entry), entry.filename.split("/")[1])


if __name__ == "__main__":
    main()
