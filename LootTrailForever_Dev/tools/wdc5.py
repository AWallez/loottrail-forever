"""Small WDC5 (DB2) reader: rows as lists of field values, with ids,
relationship (foreign key) values and strings resolved."""
import struct


class Table:
    def __init__(self, path):
        d = open(path, "rb").read()
        assert d[:4] == b"WDC5", d[:4]
        p = 4 + 4 + 128
        (self.record_count, self.field_count, self.record_size, self.string_table_size,
         self.table_hash, self.layout_hash, self.min_id, self.max_id, self.locale) = struct.unpack_from("<9I", d, p)
        p += 36
        self.flags, self.id_index = struct.unpack_from("<HH", d, p)
        p += 4
        (self.total_field_count, self.bitpacked_offset, self.lookup_columns, fsi_size, common_size,
         pallet_size, section_count) = struct.unpack_from("<7I", d, p)
        p += 28
        sections = []
        for _ in range(section_count):
            sections.append(struct.unpack_from("<Q8I", d, p))
            p += 40
        fields = []
        for _ in range(self.total_field_count):
            fields.append(struct.unpack_from("<hH", d, p))
            p += 4
        info = []
        for _ in range(fsi_size // 24):
            info.append(struct.unpack_from("<HHIIIII", d, p))
            p += 24
        pallet = d[p:p + pallet_size]
        p += pallet_size
        common = d[p:p + common_size]
        p += common_size
        self.info = info
        # pallet and common offsets per field
        pal_off, com_off = {}, {}
        po = co = 0
        for i, (_, _, add, stype, v1, v2, v3) in enumerate(info):
            if stype in (3, 4):
                pal_off[i] = po
                po += add
            elif stype == 2:
                com_off[i] = co
                co += add
        common_values = {}
        for i, off in com_off.items():
            add = info[i][2]
            vals = {}
            for k in range(add // 8):
                rid, val = struct.unpack_from("<II", common, off + k * 8)
                vals[rid] = val
            common_values[i] = vals

        assert not (self.flags & 1), "sparse table not handled"
        self.rows = []
        total_records = sum(s[2] for s in sections)
        records_size = total_records * self.record_size
        strings = {}
        prev_strings = 0
        global_index = 0
        raw_rows = []
        for (tact, foff, rcount, ssize, rec_end, idl_size, rel_size, offmap_count, copy_count) in sections:
            if tact and all(b == 0 for b in d[foff:foff + 16]):
                global_index += rcount
                prev_strings += ssize
                continue
            q = foff
            recs = d[q:q + rcount * self.record_size]
            q += rcount * self.record_size
            st = d[q:q + ssize]
            k = 0
            while k < ssize:
                e = st.index(b"\0", k)
                strings[prev_strings + k] = st[k:e].decode("utf-8", "replace")
                k = e + 1
            q += ssize
            ids = list(struct.unpack_from("<%dI" % (idl_size // 4), d, q))
            q += idl_size
            copies = [struct.unpack_from("<II", d, q + 8 * k) for k in range(copy_count)]
            q += 8 * copy_count
            q += 6 * offmap_count
            rel = {}
            if rel_size:
                n = struct.unpack_from("<I", d, q)[0]
                for k in range(n):
                    fid, idx = struct.unpack_from("<II", d, q + 12 + 8 * k)
                    rel[idx] = fid
            q += rel_size
            for r in range(rcount):
                raw_rows.append((global_index + r, recs[r * self.record_size:(r + 1) * self.record_size],
                                 ids[r] if r < len(ids) else None, rel.get(r)))
            global_index += rcount
            prev_strings += ssize
            self._copies = copies

        def bits(rec, off, size):
            v = int.from_bytes(rec, "little") >> off
            return v & ((1 << size) - 1)

        for gi, rec, rid, relv in raw_rows:
            vals = []
            for i, (boff, bsize, add, stype, v1, v2, v3) in enumerate(info):
                if stype == 0:
                    o = boff // 8
                    n = bsize // 8
                    vals.append((int.from_bytes(rec[o:o + n], "little"), gi * self.record_size + o))
                elif stype in (1, 5):
                    vals.append((bits(rec, boff, bsize), None))
                elif stype == 2:
                    vals.append((common_values[i].get(rid, v1), None))
                elif stype == 3:
                    idx = bits(rec, boff, bsize)
                    vals.append((struct.unpack_from("<I", pallet, pal_off[i] + idx * 4)[0], None))
                elif stype == 4:
                    idx = bits(rec, boff, bsize)
                    vals.append((tuple(struct.unpack_from("<%dI" % v3, pallet, pal_off[i] + idx * 4 * v3)), None))
                else:
                    vals.append((None, None))
            self.rows.append({"id": rid, "rel": relv, "vals": vals, "pos": gi})
        self.strings = strings
        self.records_size = records_size

    def string(self, row, field):
        val, pos = row["vals"][field]
        if pos is None:
            return None
        return self.strings.get(pos + val - self.records_size)
