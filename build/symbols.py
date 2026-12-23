"""Read PREL32 exports and matching MODVERSIONS CRCs from stock x86_64 ELF."""
import struct
from elftools.elf.elffile import ELFFile

with open("stock.elf", "rb") as f:
    elf = ELFFile(f)
    strings = elf.get_section_by_name("__ksymtab_strings")
    data = strings.data()
    flags = elf.get_section_by_name("__kflagstab")
    if flags is not None:
        flags = flags.data()
    for suffix in (("", "_gpl") if flags is None else ("",)):
        tab = elf.get_section_by_name("__ksymtab" + suffix)
        crcs = elf.get_section_by_name("__kcrctab" + suffix).data()
        assert tab.data_size == len(crcs) * 3
        if flags is not None:
            assert len(flags) * 4 == len(crcs) and set(flags) <= {0, 1}
        for i, (_, name, ns) in enumerate(struct.iter_unpack("<iii", tab.data())):
            base = tab["sh_addr"] + 12*i - strings["sh_addr"]
            def string(offset):
                assert 0 <= offset < len(data)
                return data[offset:data.index(b"\0", offset)].decode()
            crc, = struct.unpack_from("<I", crcs, 4*i)
            print(f"0x{crc:08x}", string(base+4+name), "vmlinux",
                  "EXPORT_SYMBOL_GPL" if suffix or (flags and flags[i]) else "EXPORT_SYMBOL", string(base+8+ns), sep="\t")
