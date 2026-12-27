using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text;
using System.Text.RegularExpressions;

public static class QuestCheck {
    // top-level fields of a Lua row
    public static List<string> Split(string body) {
        var o = new List<string>(); body = body.Trim(); body = body.Substring(1, body.Length - 2);
        int d = 0; bool q = false; var sb = new StringBuilder();
        for (int i = 0; i < body.Length; i++) {
            char c = body[i];
            if (q) { sb.Append(c); if (c == '\\') { sb.Append(body[++i]); } else if (c == '"') q = false; continue; }
            if (c == '"') { q = true; sb.Append(c); continue; }
            if (c == '{') d++; if (c == '}') d--;
            if (c == ',' && d == 0) { o.Add(sb.ToString()); sb.Length = 0; continue; }
            sb.Append(c);
        }
        o.Add(sb.ToString()); return o;
    }
    public static string Run(string ad, string dev) {
        var sb = new StringBuilder();
        var src = Lff.Read(Path.Combine(dev, "Data", "Sources.lua"));
        var iq = Lff.Table(src, "itemQuests"); var iv = Lff.Table(src, "itemVendors"); var quests = Lff.Table(src, "quests"); var roles = Lff.Table(src, "npcRoles");
        var fe = Lff.Read(Path.Combine(dev, "Data", "Forever.lua"));
        var fnpc = new HashSet<int>(Regex.Match(fe, "d\\.foreverNpcs = \\{([\\d,]+)\\}").Groups[1].Value.Split(',').Select(int.Parse));
        var f = Lff.Fdb(Path.Combine(ad, "ForeverDB"), new HashSet<string> { "quest", "qg", "qe", "qx", "rew", "vend", "vendx", "start", "npc", "item", "qrw" });
        // base: quest -> items by role
        var N = new Dictionary<int, HashSet<int>>(); var S = new Dictionary<int, HashSet<int>>(); var R = new Dictionary<int, HashSet<int>>(); var C = new Dictionary<int, HashSet<int>>();
        foreach (var kv in iq) foreach (var p in kv.Value.Split(',')) {
            var t = p[0] == 'N' ? N : p[0] == 'S' ? S : p[0] == 'R' ? R : C; int q = int.Parse(p.Substring(1));
            if (!t.ContainsKey(q)) t[q] = new HashSet<int>(); t[q].Add(kv.Key);
        }
        var hit = new Dictionary<string, int[]>();
        foreach (var r in f["qx"]) {
            int q = int.Parse(r.Key); var fl = Split(r.Value);
            for (int i = 0; i < fl.Count; i++) {
                if (!fl[i].StartsWith("{") || fl[i].Contains("=")) continue;
                foreach (Match m in Regex.Matches(fl[i], "\\d+")) {
                    int id = int.Parse(m.Value);
                    foreach (var kv in new[] { new KeyValuePair<string, Dictionary<int, HashSet<int>>>("N", N), new KeyValuePair<string, Dictionary<int, HashSet<int>>>("S", S), new KeyValuePair<string, Dictionary<int, HashSet<int>>>("R", R), new KeyValuePair<string, Dictionary<int, HashSet<int>>>("C", C) }) {
                        if (!quests.ContainsKey(q)) continue;
                        string k = "field " + (i + 1) + " " + kv.Key; if (!hit.ContainsKey(k)) hit[k] = new int[2];
                        hit[k][1]++; if (kv.Value.ContainsKey(q) && kv.Value[q].Contains(id)) hit[k][0]++;
                    }
                }
            }
        }
        sb.AppendLine("qx fields against the base (right / all): " + string.Join(", ", hit.Where(x => x.Value[0] * 3 > x.Value[1] && x.Value[1] > 20).OrderBy(x => x.Key).Select(x => x.Key + " " + x.Value[0] + "/" + x.Value[1])));
        sb.AppendLine("base N items " + N.Values.Sum(x => x.Count) + ", S " + S.Values.Sum(x => x.Count) + ", R " + R.Values.Sum(x => x.Count) + ", C " + C.Values.Sum(x => x.Count));
        int ro = 0, rc = 0, rn = 0; foreach (var r in f["rew"]) { int it = int.Parse(r.Key); foreach (Match m in Regex.Matches(r.Value, "\\d+")) { int q = int.Parse(m.Value); if (!quests.ContainsKey(q)) continue; if (R.ContainsKey(q) && R[q].Contains(it)) ro++; else if (C.ContainsKey(q) && C[q].Contains(it)) rc++; else rn++; } }
        sb.AppendLine("rew against the base: fixed " + ro + ", to choose " + rc + ", neither " + rn);
        // givers
        var qg = f["qg"].ToDictionary(x => int.Parse(x.Key), x => x.Value); int gSame = 0, gDiff = 0;
        foreach (var kv in quests) { string g; if (!qg.TryGetValue(kv.Key, out g)) continue; var b = kv.Value.Substring(kv.Value.IndexOf(':', kv.Value.IndexOf(':') + 1) + 1).Split('|')[0]; bool any = Regex.Matches(g, "([co])(\\d+)").Cast<Match>().Any(m => b.Split(',').Contains((m.Groups[1].Value == "c" ? "N" : "O") + m.Groups[2].Value)); if (any) gSame++; else gDiff++; }
        sb.AppendLine("givers: same " + gSame + ", different " + gDiff);
        // which quests are Forever's
        var rew = new Dictionary<int, List<int>>(); foreach (var r in f["rew"]) foreach (Match m in Regex.Matches(r.Value, "\\d+")) { int q = int.Parse(m.Value); if (!rew.ContainsKey(q)) rew[q] = new List<int>(); rew[q].Add(int.Parse(r.Key)); }
        var qx = f["qx"].ToDictionary(x => int.Parse(x.Key), x => Split(x.Value));
        var rows = new SortedDictionary<int, int[]>();
        foreach (var r in f["quest"]) {
            int q = int.Parse(r.Key); if (quests.ContainsKey(q) || q < 12000) { if (!quests.ContainsKey(q)) { if (!rows.ContainsKey(-1)) rows[-1] = new int[6]; rows[-1][0]++; } continue; }
            int b = q / 1000; if (!rows.ContainsKey(b)) rows[b] = new int[6]; rows[b][0]++;
            string g; qg.TryGetValue(q, out g); g = g ?? "";
            var ids = Regex.Matches(g, "[co](\\d+)").Cast<Match>().Select(m => int.Parse(m.Groups[1].Value)).ToList();
            if (ids.Any(x => x >= 250000)) rows[b][1]++; else if (ids.Any(x => x >= 200000)) rows[b][2]++;
            List<int> w; if (rew.TryGetValue(q, out w)) { if (w.Any(x => x >= 244000)) rows[b][3]++; else if (w.Any(x => x >= 190000)) rows[b][4]++; }
            List<string> x2; if (qx.TryGetValue(q, out x2) && x2.Count > 9 && Regex.Matches(x2[9], "\\d+").Cast<Match>().Any(m => int.Parse(m.Value) >= 244000)) rows[b][5]++;
        }
        sb.AppendLine("quests the base lacks, by thousand: all / giver >=250k / giver 200-250k / reward >=244k / reward 190-244k / asks >=244k");
        foreach (var r in rows) sb.AppendLine("  " + (r.Key < 0 ? "below 12k" : r.Key + "k") + ": " + string.Join(" / ", r.Value));
        // vendors
        int vF = 0, vFsod = 0, vC = 0, vCnew = 0, vOther = 0; var vn = new HashSet<int>(); var odd = new Dictionary<int, int>();
        foreach (var r in f["vend"]) {
            int it = int.Parse(r.Key); bool fi = it >= 244000, sod = it >= 190000 && it < 244000; var bv = iv.ContainsKey(it) ? new HashSet<int>(iv[it].Split(',').Select(x => int.Parse(x.Split(':')[0]))) : new HashSet<int>();
            foreach (Match m in Regex.Matches(r.Value, "\\d+")) { int v = int.Parse(m.Value); if (bv.Contains(v)) continue; if (sod) { vFsod++; continue; } if (fi) { vF++; if (v >= 200000 && v < 250000) { int c; odd.TryGetValue(v, out c); odd[v] = c + 1; } else vn.Add(v); } else if (v >= 250000) { vC++; vn.Add(v); } else if (v < 200000) vCnew++; else vOther++; }
        }
        sb.AppendLine("vendor links new: Forever items " + vF + ", Season of Discovery items " + vFsod + ", Classic items at Forever vendors " + vC + ", Classic items at Classic vendors " + vCnew + ", at 200-250k vendors " + vOther + "; vendors " + vn.Count + "; 200-250k vendors selling Forever items " + odd.Count);
        sb.AppendLine("   Classic vendors selling Forever items: " + vn.Count(x => x < 200000) + ", Forever vendors: " + vn.Count(x => x >= 250000));
        var npc = f["npc"].ToDictionary(x => int.Parse(x.Key), x => x.Value);
        sb.AppendLine("   e.g. " + string.Join(" | ", vn.Where(x => x >= 250000).Take(6).Select(x => x + " " + (npc.ContainsKey(x) ? npc[x] : "?"))));
        sb.AppendLine("   200-250k: " + string.Join(" | ", odd.OrderByDescending(x => x.Value).Take(6).Select(x => x.Key + " x" + x.Value + " " + (npc.ContainsKey(x.Key) ? npc[x.Key] : "?"))));
        sb.AppendLine("Full vend file: " + Directory.Exists(Path.Combine(ad, "ForeverDB_Full")));
        return sb.ToString();
    }
}
