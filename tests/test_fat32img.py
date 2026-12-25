import struct
import sys
import tempfile
import tracemalloc
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
from fat32img import Fat32Image, ROOT_CLUSTER, SECTOR, _parse_existing


class Fat32ReaderTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        root = Path(self.temp.name)
        src = root / "source"
        (src / "Home" / "Sub").mkdir(parents=True)
        self.payload = bytes(range(256)) * 20
        (src / "Home" / "Boot.LOG").write_bytes(self.payload)
        (src / "Home" / "Sub" / "leaf.txt").write_bytes(b"leaf")
        (src / "other.txt").write_bytes(b"unrelated")
        self.image = root / "disk.img"
        Fat32Image(self.image, 64).create_and_fill(src, {"RelicDev.TXT": b"dev\n"})

    def test_filter_finds_nested_files_and_preserves_bytes(self):
        self.assertEqual(list(_parse_existing(self.image, "boot.log")),
                         [("Home/Boot.LOG", self.payload)])
        self.assertEqual(list(_parse_existing(self.image, "RelicDev.TXT")),
                         [("RelicDev.TXT", b"dev\n")])
        self.assertEqual(list(_parse_existing(self.image, "missing")), [])

    def test_reader_uses_bounded_memory_and_releases_image(self):
        tracemalloc.start()
        try:
            rows = _parse_existing(self.image, "Boot.LOG")
            self.assertEqual(next(rows), ("Home/Boot.LOG", self.payload))
            rows.close()
            self.assertLess(tracemalloc.get_traced_memory()[1], 8 * 1024 * 1024)
        finally:
            tracemalloc.stop()
        self.image.unlink()

    def test_dotdot_cluster_is_zero_for_root_children(self):
        data = self.image.read_bytes()
        part_lba = struct.unpack_from("<I", data, 454)[0]
        bpb = data[part_lba * SECTOR:(part_lba + 1) * SECTOR]
        bps = struct.unpack_from("<H", bpb, 11)[0]
        spc = bpb[13]
        reserved = struct.unpack_from("<H", bpb, 14)[0]
        fats = bpb[16]
        fat_size = struct.unpack_from("<I", bpb, 36)[0]
        data_lba = part_lba + reserved + fats * fat_size

        def dir_entries(clus):
            off = (data_lba + (clus - 2) * spc) * bps
            raw = data[off:off + spc * bps]
            out = {}
            for i in range(0, len(raw), 32):
                e = raw[i:i + 32]
                if e[0] == 0:
                    break
                if e[11] == 0x0F:
                    continue
                name = e[0:11].decode("ascii").strip()
                c = struct.unpack_from("<H", e, 26)[0] | (struct.unpack_from("<H", e, 20)[0] << 16)
                out[name] = c
            return out

        root_ents = dir_entries(ROOT_CLUSTER)
        home_clus = root_ents["HOME"]
        home_ents = dir_entries(home_clus)
        self.assertEqual(home_ents["."], home_clus)
        self.assertEqual(home_ents[".."], 0)

        sub_clus = home_ents["SUB"]
        sub_ents = dir_entries(sub_clus)
        self.assertEqual(sub_ents["."], sub_clus)
        self.assertEqual(sub_ents[".."], home_clus)


if __name__ == "__main__":
    unittest.main()
