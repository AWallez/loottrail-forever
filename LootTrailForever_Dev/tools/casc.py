"""Minimal read-only reader for the game's local CASC storage (one product).

    python -I casc.py <wow dir> <product> fid <fileDataID> <out>
    python -I casc.py <wow dir> <product> name <path> <out>
"""
import bisect
import glob
import os
import struct
import sys
import zlib


def hashlittle2(data, pc=0, pb=0):
    length = len(data)
    a = b = c = (0xDEADBEEF + length + pc) & 0xFFFFFFFF
    c = (c + pb) & 0xFFFFFFFF
    M = 0xFFFFFFFF

    def rot(x, k):
        return ((x << k) | (x >> (32 - k))) & M

    i = 0
    while length > 12:
        a = (a + struct.unpack_from("<I", data, i)[0]) & M
        b = (b + struct.unpack_from("<I", data, i + 4)[0]) & M
        c = (c + struct.unpack_from("<I", data, i + 8)[0]) & M
        a = (a - c) & M; a ^= rot(c, 4); c = (c + b) & M
        b = (b - a) & M; b ^= rot(a, 6); a = (a + c) & M
        c = (c - b) & M; c ^= rot(b, 8); b = (b + a) & M
        a = (a - c) & M; a ^= rot(c, 16); c = (c + b) & M
        b = (b - a) & M; b ^= rot(a, 19); a = (a + c) & M
        c = (c - b) & M; c ^= rot(b, 4); b = (b + a) & M
        length -= 12
        i += 12
    if length == 0:
        return c, b
    tail = data[i:] + b"\0" * (12 - length)
    a = (a + struct.unpack_from("<I", tail, 0)[0]) & M
    b = (b + struct.unpack_from("<I", tail, 4)[0]) & M
    c = (c + struct.unpack_from("<I", tail, 8)[0]) & M
    c ^= b; c = (c - rot(b, 14)) & M
    a ^= c; a = (a - rot(c, 11)) & M
    b ^= a; b = (b - rot(a, 25)) & M
    c ^= b; c = (c - rot(b, 16)) & M
    a ^= c; a = (a - rot(c, 4)) & M
    b ^= a; b = (b - rot(a, 14)) & M
    c ^= b; c = (c - rot(b, 24)) & M
    return c, b


def name_hash(path):
    p = path.replace("/", "\\").upper().encode()
    c, b = hashlittle2(p)
    return (c << 32) | b


def blte(data):
    assert data[:4] == b"BLTE", data[:4]
    hsize = struct.unpack_from(">I", data, 4)[0]
    out = bytearray()
    if hsize == 0:
        chunks = [(len(data) - 8, None)]
        pos = 8
    else:
        count = struct.unpack_from(">I", data, 8)[0] & 0xFFFFFF
        chunks = []
        for k in range(count):
            comp, dec = struct.unpack_from(">II", data, 12 + k * 24)
            chunks.append((comp, dec))
        pos = hsize
    for comp, dec in chunks:
        chunk = data[pos:pos + comp]
        pos += comp
        mode = chunk[:1]
        if mode == b"N":
            out += chunk[1:]
        elif mode == b"Z":
            out += zlib.decompress(chunk[1:])
        elif mode == b"F":
            out += blte(chunk[1:])
        elif mode == b"E":
            if dec is None:
                raise ValueError("encrypted chunk")
            out += bytes(dec)  # no key: left blank (DB2 marks such sections)
        else:
            raise ValueError("chunk mode %r" % mode)
    return bytes(out)


class Storage:
    def __init__(self, wow, product):
        self.wow = wow
        self.data_dir = os.path.join(wow, "Data", "data")
        info = open(os.path.join(wow, ".build.info"), encoding="utf-8").read().splitlines()
        cols = [c.split("!")[0] for c in info[0].split("|")]
        row = None
        for line in info[1:]:
            vals = dict(zip(cols, line.split("|")))
            if vals.get("Product") == product:
                row = vals
        assert row, "product not found"
        bk = row["Build Key"]
        cfg = open(os.path.join(wow, "Data", "config", bk[:2], bk[2:4], bk), encoding="utf-8").read()
        conf = {}
        for line in cfg.splitlines():
            if " = " in line:
                k, v = line.split(" = ", 1)
                conf[k] = v.split()
        self.conf = conf
        self.version = row.get("Version")
        self._load_indices()
        enc = conf["encoding"]
        self._load_encoding(bytes.fromhex(enc[1]))
        self.root = self.read_ckey(bytes.fromhex(conf["root"][0]))

    def _load_indices(self):
        best = {}
        for path in glob.glob(os.path.join(self.data_dir, "*.idx")):
            name = os.path.basename(path)
            bucket, ver = name[:2], int(name[2:10], 16)
            if bucket not in best or ver > best[bucket][0]:
                best[bucket] = (ver, path)
        self.index = {}
        for _, path in best.values():
            d = open(path, "rb").read()
            hsize = struct.unpack_from("<I", d, 0)[0]
            (version, bucket, extra, size_len, off_len, key_len, off_bits,
             max_size) = struct.unpack_from("<HBBBBBBQ", d, 8)
            pos = (8 + hsize + 15) & ~15
            esize = struct.unpack_from("<I", d, pos)[0]
            pos += 8
            rec = key_len + off_len + size_len
            end = pos + esize
            mask = (1 << off_bits) - 1
            while pos + rec <= end:
                key = d[pos:pos + key_len]
                raw = int.from_bytes(d[pos + key_len:pos + key_len + off_len], "big")
                size = int.from_bytes(d[pos + key_len + off_len:pos + rec], "little")
                if key not in self.index:
                    self.index[key] = (raw >> off_bits, raw & mask, size)
                pos += rec

    def read_ekey(self, ekey):
        archive, offset, size = self.index[ekey[:9]]
        with open(os.path.join(self.data_dir, "data.%03d" % archive), "rb") as f:
            f.seek(offset)
            raw = f.read(size)
        return blte(raw[30:])

    def _load_encoding(self, ekey):
        d = self.read_ekey(ekey)
        assert d[:2] == b"EN"
        ck, ek = d[3], d[4]
        ce_kb, es_kb, ce_count, es_count = struct.unpack_from(">HHII", d, 5)
        es_block = struct.unpack_from(">I", d, 18)[0]
        pos = 22 + es_block
        self.enc_first = []
        for k in range(ce_count):
            self.enc_first.append(d[pos + k * 32:pos + k * 32 + ck])
        self.enc_pages = pos + ce_count * 32
        self.enc_page_size = ce_kb * 1024
        self.enc = d
        self.ck, self.ek = ck, ek

    def ckey_to_ekey(self, ckey):
        k = bisect.bisect_right(self.enc_first, ckey) - 1
        if k < 0:
            return None
        d = self.enc
        pos = self.enc_pages + k * self.enc_page_size
        end = pos + self.enc_page_size
        while pos < end:
            n = d[pos]
            if n == 0:
                break
            key = d[pos + 6:pos + 6 + self.ck]
            if key == ckey:
                return d[pos + 6 + self.ck:pos + 6 + self.ck + self.ek]
            pos += 6 + self.ck + n * self.ek
        return None

    def read_ckey(self, ckey):
        ekey = self.ckey_to_ekey(ckey)
        if ekey is None:
            raise KeyError(ckey.hex())
        return self.read_ekey(ekey)

    def root_lookup(self, fid=None, nhash=None):
        """ckeys for a file id or a name hash (all locales)."""
        d = self.root
        found = []
        if d[:4] == b"TSFM":
            hsize, version = struct.unpack_from("<II", d, 4)
            if hsize == 0x18 or hsize == 0x14:
                pos = hsize
            else:
                version, pos = 0, 12
            total, named = struct.unpack_from("<II", d, 12 if pos != 12 else 4)
            allow_no_names = named != total
        else:
            raise ValueError("old root format")
        while pos < len(d):
            if version >= 2:
                n, locale, f1, f2 = struct.unpack_from("<IIII", d, pos)
                f3 = d[pos + 16]
                flags = f1 | f2 | (f3 << 17)
                pos += 17
            else:
                n, flags, locale = struct.unpack_from("<III", d, pos)
                pos += 12
            deltas = struct.unpack_from("<%di" % n, d, pos)
            pos += 4 * n
            ckeys = pos
            pos += 16 * n
            has_names = not (allow_no_names and (flags & 0x10000000))
            hashes = pos if has_names else None
            if has_names:
                pos += 8 * n
            cur = 0
            for k in range(n):
                f = cur + deltas[k]
                cur = f + 1
                if fid is not None and f == fid:
                    found.append((locale, flags, d[ckeys + 16 * k:ckeys + 16 * k + 16]))
                if nhash is not None and hashes is not None:
                    if struct.unpack_from("<Q", d, hashes + 8 * k)[0] == nhash:
                        found.append((locale, flags, d[ckeys + 16 * k:ckeys + 16 * k + 16], f))
        return found


def main():
    wow, product, kind, what, out = sys.argv[1:6]
    s = Storage(wow, product)
    print("version", s.version, "index entries", len(s.index), "root bytes", len(s.root))
    if kind == "fid":
        hits = s.root_lookup(fid=int(what))
    else:
        hits = s.root_lookup(nhash=name_hash(what))
    print("hits", [(h[0], hex(h[1])) + tuple(h[3:]) for h in hits])
    if hits:
        data = s.read_ckey(hits[0][2])
        open(out, "wb").write(data)
        print("wrote", out, len(data), data[:4])


if __name__ == "__main__":
    main()
