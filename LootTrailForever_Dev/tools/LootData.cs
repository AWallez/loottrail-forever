// Reads the loot data: this addon's own tables, forever-db's light tables,
// and Questie's Wowhead chances (to check, never copied).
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

    public static double Get(Dictionary<int, Dictionary<int, double>> t, int npc, int item) {
        Dictionary<int, double> d; double p;
        return t.TryGetValue(npc, out d) && d.TryGetValue(item, out p) ? p : -1;
    }
    public static bool Near(double a, double b, double f) { return a > 0 && b > 0 && a / b <= f && b / a <= f; }

}
