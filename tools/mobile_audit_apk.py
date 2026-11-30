"""Verify packaged native code for the selected Android 16 KB ABI."""
import argparse
import struct
import zipfile

PAGE = 16384
MACHINES = {"arm64-v8a": 183, "x86_64": 62}


def check_elf(name, data, machine):
    header = struct.unpack_from("<16sHHIQQQIHHHHHH", data)
    ident, _, actual_machine = header[:3]
    if ident[:6] != b"\x7fELF\x02\x01" or actual_machine != machine:
        raise ValueError(f"{name}: incorrect ELF architecture")
    loads = []
    for index in range(header[10]):
        segment = struct.unpack_from("<IIQQQQQQ", data, header[5] + index * header[9])
        kind, _, offset, address, _, _, _, alignment = segment
        if kind == 1:
            loads.append(alignment)
            if alignment < PAGE or (address - offset) % PAGE:
                raise ValueError(f"{name}: PT_LOAD cannot map on 16 KB pages")
    if not loads:
        raise ValueError(f"{name}: missing PT_LOAD")
    print(f"{name}: PT_LOAD alignment {loads}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("apk")
    parser.add_argument("abi", choices=MACHINES)
    args = parser.parse_args()
    with zipfile.ZipFile(args.apk) as apk:
        bad = apk.testzip()
        if bad:
            raise ValueError(f"CRC check failed for {bad}")
        native = [entry for entry in apk.infolist()
                  if entry.filename.startswith("lib/") and entry.filename.endswith(".so")]
        expected = f"lib/{args.abi}/"
        if {entry.filename.split("/")[1] for entry in native} != {args.abi}:
            raise ValueError(f"expected exactly one ABI: {args.abi}")
        if expected + "libflutter.so" not in {entry.filename for entry in native}:
            raise ValueError("missing Flutter engine")
        for entry in native:
            if entry.compress_type != zipfile.ZIP_DEFLATED:
                raise ValueError(f"{entry.filename}: expected an extractable compressed library")
            check_elf(entry.filename, apk.read(entry), MACHINES[args.abi])


if __name__ == "__main__":
    main()
