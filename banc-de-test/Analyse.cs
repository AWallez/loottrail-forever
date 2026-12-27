using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text;
using System.Text.RegularExpressions;

public class Link { public double P; public bool Quest, World, Unsure, X, V; public int Q; }

public static class Lff {
    static readonly CultureInfo I = CultureInfo.InvariantCulture;
    public static string Read(string f) { return File.ReadAllText(f, Encoding.UTF8); }

    public static Dictionary<int, string> Table(string text, string name) {
        var d = new Dictionary<int, string>();
        var m = Regex.Match(text, "ns\\.data\\." + name + "\\s*=\\s*\\{");
        if (!m.Success) return d;
        int j = text.IndexOf("\n}", m.Index);
        foreach (Match x in Regex.Matches(text.Substring(m.Index, j - m.Index), "\\[(\\d+)\\]\\s*=\\s*\"((?:[^\"\\\\]|\\\\.)*)\""))
            d[int.Parse(x.Groups[1].Value)] = x.Groups[2].Value;
        return d;
    }

    // one loot string decoded: item -> link
    public static Dictionary<int, Link> Decode(string s, Dictionary<int, string> refs) {
        var r = new Dictionary<int, Link>();
        Action<int, int, double, string> add = (id, q, p, ex) => {
            Link l;
            if (!r.TryGetValue(id, out l)) {
                l = new Link { Q = q, P = p, Quest = ex.Contains("Q"), World = ex.Contains("W"), Unsure = ex.Contains("U"),
                    X = ex.Contains("X"), V = ex.Contains("V") };
                r[id] = l;
            } else {
                l.P = 1 - (1 - l.P) * (1 - p);
                l.Quest &= ex.Contains("Q"); l.World &= ex.Contains("W"); l.Unsure &= ex.Contains("U");
            }
        };
        foreach (var part in s.Split(';')) {
            if (part.Length == 0) continue;
            var x = part.Split(':');
            if (part[0] == 'R') {
                int rf = int.Parse(x[0].Substring(1)); string rs;
                if (!refs.TryGetValue(rf, out rs)) continue;
                double lp = double.Parse(x[1], I) / 100; int k = int.Parse(x[2]);
                foreach (var rp in rs.Split(';')) {
                    var y = rp.Split(':'); if (y.Length < 3) continue;
                    add(int.Parse(y[0]), int.Parse(y[1]), lp * (1 - Math.Pow(1 - double.Parse(y[2], I) / 100, k)), y.Length > 3 ? y[3] : "");
                }
            } else if (x.Length >= 3) add(int.Parse(x[0]), int.Parse(x[1]), double.Parse(x[2], I) / 100, x.Length > 3 ? x[3] : "");
        }
        return r;
    }

    public static HashSet<int> WorldItems(Dictionary<int, string> refs) {
        var h = new HashSet<int>();
        foreach (var s in refs.Values) foreach (var p in s.Split(';')) {
            var y = p.Split(':'); if (y.Length > 3 && y[3].Contains("W")) h.Add(int.Parse(y[0]));
        }
        return h;
    }

    // forever-db: table -> lines (key, body)
    public static Dictionary<string, List<KeyValuePair<string, string>>> Fdb(string dir, HashSet<string> want) {
        var o = new Dictionary<string, List<KeyValuePair<string, string>>>();
        foreach (var w in want) o[w] = new List<KeyValuePair<string, string>>();
        foreach (var f in Directory.GetFiles(dir, "ForeverDB*.lua").OrderBy(x => x)) {
            string cur = null;
            foreach (var l in File.ReadLines(f, Encoding.UTF8)) {
                var m = Regex.Match(l, "local t = D\\.(\\w+)");
                if (m.Success) { cur = m.Groups[1].Value; continue; }
                if (l.StartsWith("end)()")) { cur = null; continue; }
                if (cur == null || !want.Contains(cur) || !l.StartsWith("t[")) continue;
                int a = l.IndexOf("]=");
                o[cur].Add(new KeyValuePair<string, string>(l.Substring(2, a - 2).Trim('"'), l.Substring(a + 2).TrimEnd()));
            }
        }
        return o;
    }

    // item -> { npc, chance } lists turned into npc -> item -> chance
    public static Dictionary<int, Dictionary<int, double>> ByNpc(List<KeyValuePair<string, string>> rows) {
        var o = new Dictionary<int, Dictionary<int, double>>();
        foreach (var r in rows) {
            int item; if (!int.TryParse(r.Key, out item)) continue;
            var v = r.Value.Trim('{', '}').Split(',');
            for (int i = 0; i + 1 < v.Length; i += 2) {
                int npc, p; if (!int.TryParse(v[i], out npc) || !int.TryParse(v[i + 1], out p)) continue;
                Dictionary<int, double> d; if (!o.TryGetValue(npc, out d)) { d = new Dictionary<int, double>(); o[npc] = d; }
                d[item] = p / 10000.0;
            }
        }
        return o;
    }

    public static Dictionary<int, Dictionary<int, double>> Polestar(string dir) {
        var o = new Dictionary<int, Dictionary<int, double>>();
        foreach (var f in Directory.GetFiles(dir, "*.lua")) {
            if (!Regex.IsMatch(Path.GetFileName(f), "^(Items|Recipes|Mounts|Pets)")) continue;
            foreach (Match m in Regex.Matches(Read(f), "\\\\n(\\d+)\\\\t([^\\\\]*)"))
                foreach (Match d in Regex.Matches(m.Groups[2].Value, "(?<=[;|])d(\\d+)(?:,(\\d+(?:\\.\\d+)?))?")) {
                    int npc = int.Parse(d.Groups[1].Value), item = int.Parse(m.Groups[1].Value);
                    Dictionary<int, double> x; if (!o.TryGetValue(npc, out x)) { x = new Dictionary<int, double>(); o[npc] = x; }
                    x[item] = d.Groups[2].Success ? double.Parse(d.Groups[2].Value, I) / 100 : 0;
                }
        }
        return o;
    }

    public static Dictionary<int, Dictionary<int, double>> QuestieWowhead(string file) {
        var o = new Dictionary<int, Dictionary<int, double>>();
        var t = Read(file); int a = t.IndexOf("wowheadData"); int b = t.IndexOf("]]", a);
        foreach (Match m in Regex.Matches(t.Substring(a, b - a), "\\[(\\d+)\\]\\s*=\\s*\\{([^{}]*)\\}")) {
            int item = int.Parse(m.Groups[1].Value);
            foreach (Match d in Regex.Matches(m.Groups[2].Value, "\\[(\\d+)\\]\\s*=\\s*([\\d.]+)")) {
                int npc = int.Parse(d.Groups[1].Value);
                Dictionary<int, double> x; if (!o.TryGetValue(npc, out x)) { x = new Dictionary<int, double>(); o[npc] = x; }
                x[item] = double.Parse(d.Groups[2].Value, I) / 100;
            }
        }
        return o;
    }

    static double Get(Dictionary<int, Dictionary<int, double>> t, int npc, int item) {
        Dictionary<int, double> d; double p;
        return t.TryGetValue(npc, out d) && d.TryGetValue(item, out p) ? p : -1;
    }
    static bool Near(double a, double b, double f) { return a > 0 && b > 0 && a / b <= f && b / a <= f; }

    public static string Report(string ad) {
        var sb = new StringBuilder();
        string data = Path.Combine(ad, "LootTrailForever_Dev", "Data");
        var cre = Table(Read(Path.Combine(data, "Creatures.lua")), "creatures");
        var info = Table(Read(Path.Combine(data, "Creatures.lua")), "npcInfo");
        var refs = Table(Read(Path.Combine(data, "References.lua")), "refs");
        var names = Read(Path.Combine(data, "Names.lua"));
        var cn = Table(names, "creatureNames"); var inm = Table(names, "itemNames");
        var world = WorldItems(refs);
        var fdb = Fdb(Path.Combine(ad, "ForeverDB"), new HashSet<string> { "drop", "odrop", "idrop", "npc", "item", "dng", "ind", "skin", "spw", "vend", "area", "umap" });
        var fd = ByNpc(fdb["drop"]);
        var po = Polestar(Path.Combine(ad, "Polestar_Codex"));
        var wh = QuestieWowhead(Path.Combine(ad, "QuestieDB", "support", "Forever", "DropTables", "classicItemDrops.lua"));
        sb.AppendLine("base creatures " + cre.Count + ", forever-db creatures with loot " + fd.Count + ", Polestar " + po.Count + ", Questie/Wowhead " + wh.Count);

        // ids: where Season of Discovery ends and Forever begins
        Func<IEnumerable<int>, string> hist = ids => string.Join(" ", ids.Where(x => x >= 190000).GroupBy(x => x / 5000 * 5).OrderBy(g => g.Key).Select(g => g.Key + "k:" + g.Count()));
        sb.AppendLine("npc ids with loot by 5k: " + hist(fd.Keys));
        sb.AppendLine("item ids dropped by 5k: " + hist(fd.Values.SelectMany(x => x.Keys).Distinct()));
        sb.AppendLine("Polestar npc ids by 5k: " + hist(po.Keys));

        int pairs = 0, unsure = 0, uFd = 0, uFdLow = 0, uPo = 0, uPoLow = 0, uWh = 0, uBoth = 0, uBothNear = 0;
        int outFd = 0, outAgree = 0, outAgreeWh = 0; var ex = new List<string>(); var exU = new List<string>();
        int missKnown = 0, missNew = 0, missNewP = 0, missOldP = 0, missOldPo = 0; var exM = new List<string>();
        int whPairs = 0, whNear = 0, whFar = 0, whAgreeOther = 0;
        foreach (var kv in cre) {
            var b = Decode(kv.Value, refs); int npc = kv.Key;
            foreach (var l in b) {
                if (l.Value.World) continue;
                pairs++;
                double f = Get(fd, npc, l.Key), p = Get(po, npc, l.Key), w = Get(wh, npc, l.Key), bp = l.Value.P;
                if (l.Value.Unsure) {
                    unsure++;
                    if (f > 0) { uFd++; if (f < 0.9) uFdLow++; }
                    if (p > 0) { uPo++; if (p < 0.9) uPoLow++; }
                    if (w > 0) uWh++;
                    if (f > 0 && f < 0.9 && p > 0 && p < 0.9) { uBoth++; if (Near(f, p, 1.3)) uBothNear++; }
                    if (exU.Count < 14 && f > 0 && p > 0) exU.Add(string.Format(I, "{0} {1} / {2} {3}: base {4:0.#} fdb {5:0.#} polestar {6:0.#} wowhead {7:0.#}", npc, cn.ContainsKey(npc) ? cn[npc] : "?", l.Key, inm.ContainsKey(l.Key) ? inm[l.Key] : "?", bp * 100, f * 100, p * 100, w * 100));
                } else if (!l.Value.V) {
                    if (f > 0 && bp >= 0.01 && !Near(bp, f, 3)) {
                        outFd++;
                        if (p > 0 && Near(f, p, 1.3)) { outAgree++; if (ex.Count < 22) ex.Add(string.Format(I, "{0} {1} / {2} {3}: base {4:0.##}{8} fdb {5:0.##} polestar {6:0.##} wowhead {7:0.##}", npc, cn.ContainsKey(npc) ? cn[npc] : "?", l.Key, inm.ContainsKey(l.Key) ? inm[l.Key] : "?", bp * 100, f * 100, p * 100, w * 100, l.Value.X ? "(X)" : "")); }
                        if (w > 0 && Near(f, w, 1.3)) outAgreeWh++;
                    }
                }
                if (w > 0 && !l.Value.Quest) { whPairs++; if (Near(bp, w, 1.5)) whNear++; else if (!Near(bp, w, 3)) { whFar++; if (f > 0 && Near(f, w, 1.3)) whAgreeOther++; } }
            }
            Dictionary<int, double> d;
            if (fd.TryGetValue(npc, out d)) foreach (var x in d) {
                if (b.ContainsKey(x.Key) || world.Contains(x.Key)) continue;
                missKnown++;
                if (x.Key >= 245000) { missNew++; if (x.Value > 0) missNewP++; }
                else if (x.Key < 200000 && x.Value > 0) { missOldP++; if (Get(po, npc, x.Key) > 0) { missOldPo++; if (exM.Count < 10) exM.Add(string.Format(I, "{0} {1} / {2} {3}: fdb {4:0.##} polestar {5:0.##}", npc, cn.ContainsKey(npc) ? cn[npc] : "?", x.Key, inm.ContainsKey(x.Key) ? inm[x.Key] : "?", x.Value * 100, Get(po, npc, x.Key) * 100)); } }
            }
        }
        sb.AppendLine("base own (not world) pairs " + pairs);
        sb.AppendLine("UNSURE " + unsure + ": forever-db has " + uFd + " (below 90 %: " + uFdLow + "), Polestar " + uPo + " (below 90 %: " + uPoLow + "), Wowhead via Questie " + uWh + ", both below 90 % " + uBoth + " and close " + uBothNear);
        foreach (var e in exU) sb.AppendLine("   " + e);
        sb.AppendLine("DISAGREE base>=1% and forever-db x3 apart: " + outFd + ", of which Polestar agrees with forever-db " + outAgree + ", Wowhead agrees " + outAgreeWh);
        foreach (var e in ex) sb.AppendLine("   " + e);
        sb.AppendLine("WOWHEAD (Questie, not quest-only): " + whPairs + " pairs, within x1.5 " + whNear + ", over x3 " + whFar + " (forever-db sides with Wowhead in " + whAgreeOther + ")");
        sb.AppendLine("MISSING on known creatures: " + missKnown + " (Forever items " + missNew + ", with a chance " + missNewP + "; Classic items with a chance " + missOldP + ", Polestar has them too " + missOldPo + ")");
        foreach (var e in exM) sb.AppendLine("   " + e);
        int newNpc = 0, newLinks = 0, newP = 0; foreach (var kv in fd) if (kv.Key >= 245000) { newNpc++; newLinks += kv.Value.Count; newP += kv.Value.Count(x => x.Value > 0); }
        sb.AppendLine("FOREVER creatures (>=245000) in forever-db: " + newNpc + ", links " + newLinks + ", with a chance " + newP);
        sb.AppendLine("ind sample: " + string.Join(" | ", fdb["ind"].Where(x => x.Key.StartsWith("c2")).Take(6).Select(x => x.Key + "=" + x.Value)));
        sb.AppendLine("dng new: " + string.Join(" | ", fdb["dng"].Where(x => Regex.IsMatch(x.Value, "Thanes|Alcaz|Blackmaw|Dalaran|Excavation|Krol|Lordaeron|Drowned|Shaper")).Select(x => x.Key + "=" + x.Value)));
        sb.AppendLine("spw of Forever creatures: " + fdb["spw"].Count(x => Regex.IsMatch(x.Key, "^c2[5-9]\\d{4}$")) + " e.g. " + string.Join(" | ", fdb["spw"].Where(x => Regex.IsMatch(x.Key, "^c2[5-9]\\d{4}$")).Take(3).Select(x => x.Key + "=" + x.Value.Substring(0, Math.Min(90, x.Value.Length)))));
        var sp = Table(Read(Path.Combine(data, "Spawns.lua")), "npcSpawns");
        sb.AppendLine("spawn format check: base 61 = " + (sp.ContainsKey(61) ? sp[61] : "?") + " / fdb = " + fdb["spw"].First(x => x.Key == "c61").Value);
        var mp = fdb["spw"].Where(x => Regex.IsMatch(x.Key, "^c2[5-9]\\d{4}$")).SelectMany(x => Regex.Matches(x.Value, "\\{(\\d+),").Cast<Match>().Select(y => y.Groups[1].Value)).GroupBy(x => x).OrderByDescending(g => g.Count()).Select(g => g.Key + ":" + g.Count());
        sb.AppendLine("maps of Forever spawns: " + string.Join(" ", mp.Take(20)));
        sb.AppendLine("skin rows " + fdb["skin"].Count + ", vend sample " + string.Join(" | ", fdb["vend"].Take(2).Select(x => x.Key + "=" + x.Value.Substring(0, Math.Min(80, x.Value.Length)))));
        return sb.ToString();
    }
}
