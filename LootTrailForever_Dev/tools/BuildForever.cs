// Builds Data/Forever.lua: what Forever adds to the Classic data, and the
// chances of it that are shown wrong. Run by tools/build_forever.ps1.
//
// Rules:
//  - the Classic chances stay, unless forever-db has another one that Wowhead's
//    figures confirm (through Questie's tables, to check only), or the chance
//    was already marked as doubtful (it stays marked);
//  - Forever's creatures, items, vendors and quests come from forever-db
//    (GPL-3.0); what it says of Classic's own vendors and quests is left out;
//  - nothing of the Season of Discovery.
using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text;
using System.Text.RegularExpressions;

public static class BuildForever {
    const int ITEM_FROM = 244000;      // Forever's own items start there
    const int NPC_SURE = 250000;       // above: Forever's own creatures
    const int NPC_MAYBE = 240000;      // from there: Forever's if they give its items or stand in its dungeons
    const int QUEST_FROM = 91000;      // Forever's own quests start there
    const int QUEST_MAYBE = 76000;     // from there: Forever's if their giver or their items are
    const int PEOPLE_FROM = 245000;    // Forever's own vendors and quest givers
    const int CLASS_QUEST = 12;
    const int SPREAD = 10;             // an item without a chance listed on more creatures than this is noise,
    const double ONE_PLACE = 0.7;      // unless this share of them are in one place: the common loot of a dungeon, a zone
    const int THIN = 20;               // a chance that rests on fewer loots than this says so (as S.THIN in Sources.lua)
    static readonly CultureInfo I = CultureInfo.InvariantCulture;

    // Forever's new dungeons and raids: area -> instance map (the client's own numbers).
    static readonly Dictionary<int, int> DUNGEONS = new Dictionary<int, int> {
        { 16544, 2959 }, { 16550, 2970 }, { 16554, 2974 }, { 16611, 2999 }, { 16620, 2994 },
        { 16667, 3001 }, { 16732, 2998 }, { 16842, 3039 }, { 16919, 3065 },
        { 16597, 2981 }, { 16871, 3052 },
    };
    static readonly HashSet<int> RAIDS = new HashSet<int> { 2981, 3052 };

    static string Pct(double p) {
        double v = p * 100;
        return v >= 10 ? v.ToString("0.#", I) : v >= 1 ? v.ToString("0.##", I) : v.ToString("0.###", I);
    }
    static string Esc(string s) { return s.Replace("\\", "\\\\").Replace("\"", "\\\""); }
    // the first strings and numbers of a "{...}" row
    static List<string> Fields(string body) {
        var o = new List<string>();
        foreach (Match m in Regex.Matches(body.Trim().TrimStart('{').TrimEnd('}'), "\"((?:[^\"\\\\]|\\\\.)*)\"|([^,\"]+)"))
            o.Add(m.Groups[1].Success && m.Value.StartsWith("\"") ? "\"" + m.Groups[1].Value : m.Groups[2].Value);
        return o;
    }
    // the top-level fields of a "{...}" row, tables whole
    static List<string> TopFields(string body) {
        var o = new List<string>(); body = body.Trim(); body = body.Substring(1, body.Length - 2);
        int d = 0; bool q = false; var sb = new StringBuilder();
        for (int i = 0; i < body.Length; i++) {
            char c = body[i];
            if (q) { sb.Append(c); if (c == '\\' && i + 1 < body.Length) sb.Append(body[++i]); else if (c == '"') q = false; continue; }
            if (c == '"') { q = true; sb.Append(c); continue; }
            if (c == '{') d++; if (c == '}') d--;
            if (c == ',' && d == 0) { o.Add(sb.ToString()); sb.Length = 0; continue; }
            sb.Append(c);
        }
        o.Add(sb.ToString()); return o;
    }
    static string Str(List<string> f, int i) { return i < f.Count && f[i].StartsWith("\"") ? f[i].Substring(1).Replace("\\\"", "\"").Replace("\\\\", "\\") : null; }
    static int Num(List<string> f, int i) { int n; return i < f.Count && int.TryParse(f[i], out n) ? n : -1; }

    static void Out(StringBuilder sb, string table, SortedDictionary<int, string> rows, bool quoted) {
        if (rows.Count == 0) return;
        sb.Append("put(\"" + table + "\", {\n");
        foreach (var r in rows) sb.Append("[" + r.Key + "]=" + (quoted ? "\"" + Esc(r.Value) + "\"" : r.Value) + ",\n");
        sb.Append("})\n");
    }

    public static string Run(string ad, string dev, string version, string built) {
        var log = new StringBuilder();
        string data = Path.Combine(dev, "Data");
        Func<string, string> read = f => Lff.Read(Path.Combine(data, f + ".lua"));
        string creText = read("Creatures"), refText = read("References"), nameText = read("Names"), objText = read("Objects"), conText = read("Containers"), mapText = read("Maps");
        var cre = Lff.Table(creText, "creatures"); var creH = Lff.Table(creText, "creaturesHorde"); var info = Lff.Table(creText, "npcInfo");
        var refs = Lff.Table(refText, "refs"); var world = Lff.WorldItems(refs);
        var cn = Lff.Table(nameText, "creatureNames"); var inm = Lff.Table(nameText, "itemNames"); var on = Lff.Table(nameText, "objectNames");
        var con = Lff.Table(conText, "containers");
        var objLoot = new HashSet<int>(); { var m = Regex.Match(objText, "ns\\.data\\.objectLoot\\s*=\\s*\\{"); int j = objText.IndexOf("\n}", m.Index); foreach (Match x in Regex.Matches(objText.Substring(m.Index, j - m.Index), "\\[(\\d+)\\]=")) objLoot.Add(int.Parse(x.Groups[1].Value)); }
        var areaOfUi = new Dictionary<int, int>(); { var m = Regex.Match(mapText, "ns\\.data\\.zoneUiMap\\s*=\\s*\\{"); int j = mapText.IndexOf("\n}", m.Index); foreach (Match x in Regex.Matches(mapText.Substring(m.Index, j - m.Index), "\\[(\\d+)\\]=(\\d+)")) areaOfUi[int.Parse(x.Groups[2].Value)] = int.Parse(x.Groups[1].Value); }
        var fdb = Lff.Fdb(Path.Combine(ad, "ForeverDB"), new HashSet<string> { "drop", "odrop", "idrop", "npc", "item", "obj", "dng", "ind", "skin", "spm", "vend", "quest", "qg", "qe", "qx", "rew", "seen", "seenq" });
        // the full lists of vendors when they are there (the light ones stop at 30)
        string full = Path.Combine(ad, "ForeverDB_Full");
        if (Directory.Exists(full)) { var fv = Lff.Fdb(full, new HashSet<string> { "vend", "rew" }); if (fv["vend"].Count >= fdb["vend"].Count) fdb["vend"] = fv["vend"]; if (fv["rew"].Count >= fdb["rew"].Count) fdb["rew"] = fv["rew"]; }
        string srcText = read("Sources"); var oldV = Lff.Table(srcText, "itemVendors"); var oldQ = Lff.Table(srcText, "quests"); var oldIq = Lff.Table(srcText, "itemQuests");
        var drop = Lff.ByNpc(fdb["drop"]); var odrop = Lff.ByNpc(fdb["odrop"]); var idrop = Lff.ByNpc(fdb["idrop"]); var skin = Lff.ByNpc(fdb["skin"]);
        var npcs = fdb["npc"].GroupBy(x => x.Key).ToDictionary(g => int.Parse(g.Key), g => Fields(g.First().Value));
        var items = fdb["item"].GroupBy(x => x.Key).ToDictionary(g => int.Parse(g.Key), g => Fields(g.First().Value));
        var objs = fdb["obj"].GroupBy(x => x.Key).ToDictionary(g => int.Parse(g.Key), g => Fields(g.First().Value));
        var wh = Lff.QuestieWowhead(Path.Combine(ad, "QuestieDB", "support", "Forever", "DropTables", "classicItemDrops.lua"));
        var inDungeon = new Dictionary<int, int>();
        foreach (var r in fdb["ind"]) {
            var k = Regex.Match(r.Key, "^c(\\d+)$"); if (!k.Success) continue;
            foreach (Match a in Regex.Matches(r.Value, "\\d+")) { int map; if (DUNGEONS.TryGetValue(int.Parse(a.Value), out map)) { inDungeon[int.Parse(k.Groups[1].Value)] = map; break; } }
        }
        Func<int, int> quality = it => { List<string> f; int q; return items.TryGetValue(it, out f) && (q = Num(f, 1)) >= 0 && q <= 7 ? q : 1; };
        Func<int, bool> discoveryItem = it => it >= 190000 && it < ITEM_FROM;
        Func<int, bool> ours = n => n >= NPC_SURE || (n >= NPC_MAYBE && (inDungeon.ContainsKey(n) || (drop.ContainsKey(n) && drop[n].Keys.Any(x => x >= ITEM_FROM))));
        var spread = new Dictionary<int, int>(); foreach (var d in drop.Values) foreach (var x in d.Keys) { int c; spread.TryGetValue(x, out c); spread[x] = c + 1; }
        // where a creature is: our places, forever-db's maps and dungeons
        var ourPlaces = Lff.Table(read("Places"), "npcPlaces"); var mapsOf = fdb["spm"].GroupBy(x => x.Key).ToDictionary(g => g.Key, g => g.First().Value); var insOf = fdb["ind"].GroupBy(x => x.Key).ToDictionary(g => g.Key, g => g.First().Value);
        Func<int, HashSet<string>> placesOf = n => {
            var o = new HashSet<string>(); string s;
            if (ourPlaces.TryGetValue(n, out s)) foreach (Match m in Regex.Matches(s, "[AIU]\\d+")) o.Add(m.Value);
            if (mapsOf.TryGetValue("c" + n, out s)) foreach (Match m in Regex.Matches(s, "\\[(\\d+)\\]=\\{")) o.Add("m" + m.Groups[1].Value);
            if (insOf.TryGetValue("c" + n, out s)) foreach (Match m in Regex.Matches(s, "\\d+")) o.Add("d" + m.Value);
            return o;
        };
        var perPlace = new Dictionary<int, Dictionary<string, int>>();
        foreach (var d in drop) { HashSet<string> at = null; foreach (var x in d.Value.Keys) { if (spread[x] <= SPREAD || x < ITEM_FROM) continue; at = at ?? placesOf(d.Key); Dictionary<string, int> t; if (!perPlace.TryGetValue(x, out t)) perPlace[x] = t = new Dictionary<string, int>(); foreach (var p in at) { int c; t.TryGetValue(p, out c); t[p] = c + 1; } } }
        Func<int, bool> noise = it => { Dictionary<string, int> t; return spread[it] > SPREAD && !(perPlace.TryGetValue(it, out t) && t.Count > 0 && t.Values.Max() >= ONE_PLACE * spread[it]); };
        log.AppendLine("items without a chance on many creatures: " + spread.Count(x => x.Value > SPREAD && x.Key >= ITEM_FROM && drop.Values.Any(d => { double p; return d.TryGetValue(x.Key, out p) && p <= 0; }) && !noise(x.Key)) + " kept, common loot of one place");
        // "T<n>": the chance is players' records alone, n loots, too few to be sure
        Func<string, Dictionary<string, Dictionary<int, int[]>>> counts = name => {
            var o = new Dictionary<string, Dictionary<int, int[]>>();
            foreach (var r in fdb[name]) { var t = new Dictionary<int, int[]>(); foreach (Match m in Regex.Matches(r.Value, "\\[(\\d+)\\]=\\{(\\d+),(\\d+)\\}")) t[int.Parse(m.Groups[1].Value)] = new[] { int.Parse(m.Groups[2].Value), int.Parse(m.Groups[3].Value) }; o[r.Key] = t; }
            return o;
        };
        var seen = counts("seen"); var needed = counts("seenq");
        // how many loots a chance rests on, as Readers.lua tells it (0: not players' records alone)
        Func<string, int, double, int> loots = (who, it, p) => {
            Dictionary<int, int[]> t; int[] k;
            if (p <= 0) return 0;
            if (needed.TryGetValue(who, out t) && t.TryGetValue(it, out k) && k[1] > 0) return k[1];
            if (!seen.TryGetValue(who, out t) || !t.TryGetValue(it, out k) || k[1] <= 0) return 0;
            if (Math.Abs((double)k[0] / k[1] - p) < 0.001) return k[1];
            // a quest item is counted over the loots of those who needed it: fewer, and their number shows in the chance
            // (Forever's own creatures and items alone: on Classic's, the chance may be a server database's)
            if (int.Parse(who.Substring(1)) < NPC_MAYBE && it < ITEM_FROM) return 0;
            int n = (int)Math.Round(k[0] / p);
            return n >= k[0] && n > 0 && n < k[1] && Math.Abs((double)k[0] / n - p) < 0.00011 ? n : 0;
        };
        int thins = 0;
        Func<string, int, double, string> few = (who, it, p) => { int n = loots(who, it, p); if (n <= 0 || n >= THIN) return ""; thins++; return "T" + n; };
        var usedItems = new HashSet<int>();

        // 0. Forever's quests and vendors
        var titles = fdb["quest"].ToDictionary(x => int.Parse(x.Key), x => Fields(x.Value));
        var givers = fdb["qg"].ToDictionary(x => int.Parse(x.Key), x => Regex.Matches(x.Value, "([co])(\\d+)").Cast<Match>().Select(m => (m.Groups[1].Value == "c" ? "N" : "O") + m.Groups[2].Value).Distinct().ToList());
        var rewards = new Dictionary<int, List<int>>();
        foreach (var r in fdb["rew"]) { int it; if (!int.TryParse(r.Key, out it) || discoveryItem(it)) continue; foreach (Match m in Regex.Matches(r.Value, "\\d+")) { int q = int.Parse(m.Value); if (!rewards.ContainsKey(q)) rewards[q] = new List<int>(); rewards[q].Add(it); } }
        // the tenth field of a quest's row: the items it asks for (checked against the Classic data: 3325 of 3327)
        var asks = new Dictionary<int, List<int>>();
        foreach (var r in fdb["qx"]) { var fl = TopFields(r.Value); if (fl.Count > 9 && fl[9].StartsWith("{") && !fl[9].Contains("=")) asks[int.Parse(r.Key)] = Regex.Matches(fl[9], "\\d+").Cast<Match>().Select(m => int.Parse(m.Value)).Where(x => !discoveryItem(x)).ToList(); }
        var newQuests = new SortedDictionary<int, string>(); var iqAdd = new SortedDictionary<int, string>(); var qiAdd = new SortedDictionary<int, string>(); var vAdd = new SortedDictionary<int, string>();
        var people = new SortedDictionary<int, string>(); var askedItems = new HashSet<int>(); var objectGivers = new HashSet<int>(); int qLinks = 0, vLinks = 0;
        Action<int, char> role = (n, c) => { string s; people.TryGetValue(n, out s); s = s ?? ""; if (s.IndexOf(c) < 0) people[n] = s + c; };
        foreach (var kv in titles.OrderBy(x => x.Key)) {
            int q = kv.Key; if (oldQ.ContainsKey(q) || q < QUEST_MAYBE) continue;
            List<string> g; givers.TryGetValue(q, out g); g = g ?? new List<string>(); List<int> rw, ak; rewards.TryGetValue(q, out rw); asks.TryGetValue(q, out ak); rw = rw ?? new List<int>(); ak = ak ?? new List<int>();
            bool forever = q >= QUEST_FROM || g.Any(x => int.Parse(x.Substring(1)) >= PEOPLE_FROM && x[0] == 'N') || rw.Any(x => x >= ITEM_FROM) || ak.Any(x => x >= ITEM_FROM);
            string title = Str(kv.Value, 0);
            if (!forever || string.IsNullOrEmpty(title) || (g.Count == 0 && rw.Count == 0 && ak.Count == 0)) continue;
            int lvl = Num(kv.Value, 1), min = Num(kv.Value, 2);
            newQuests[q] = (lvl > 0 && lvl <= 100 ? lvl : -1) + ":" + (min > 0 && min <= 100 ? min : 0) + ":" + string.Join(",", g) + "|" + title;
            foreach (var x in g) if (x[0] == 'N') role(int.Parse(x.Substring(1)), 'Q'); else objectGivers.Add(int.Parse(x.Substring(1)));
            foreach (var it in rw.Distinct()) { iqAdd[it] = (iqAdd.ContainsKey(it) ? iqAdd[it] + "," : "") + "R" + q; usedItems.Add(it); qLinks++; }
            foreach (var it in ak.Distinct()) { iqAdd[it] = (iqAdd.ContainsKey(it) ? iqAdd[it] + "," : "") + "N" + q; qiAdd[it] = (qiAdd.ContainsKey(it) ? qiAdd[it] + "," : "") + q; askedItems.Add(it); usedItems.Add(it); qLinks++; }
        }
        foreach (var r in fdb["vend"]) {
            int it; if (!int.TryParse(r.Key, out it) || discoveryItem(it)) continue;
            var had = new HashSet<string>(oldV.ContainsKey(it) ? oldV[it].Split(',').Select(x => x.Split(':')[0]) : new string[0]);
            var mine = new List<string>();
            foreach (Match m in Regex.Matches(r.Value, "\\d+")) { int v = int.Parse(m.Value); if (had.Contains(m.Value) || (it < ITEM_FROM && v < PEOPLE_FROM) || mine.Contains(v + ":0")) continue; mine.Add(v + ":0"); role(v, 'V'); vLinks++; }
            if (mine.Count > 0) { vAdd[it] = string.Join(",", mine); usedItems.Add(it); }
        }
        // a quest item: a quest asks for it, and the game files it so
        Func<int, string> questMark = it => { List<string> f; return askedItems.Contains(it) && items.TryGetValue(it, out f) && Num(f, 4) == CLASS_QUEST ? "Q" : ""; };
        log.AppendLine("Forever quests " + newQuests.Count + " (" + newQuests.Values.Count(x => !Regex.IsMatch(x, "^-?\\d+:\\d+:\\|")) + " with who gives them), item links " + qLinks + "; vendor links " + vLinks + " for " + vAdd.Count + " items; people " + people.Count);

        // 1. Forever's creatures
        var newCre = new SortedDictionary<int, string>(); var newInfo = new SortedDictionary<int, string>(); var newCn = new SortedDictionary<int, string>();
        var newRoles = new SortedDictionary<int, string>(); var newSpots = new SortedDictionary<int, string>(); var newPlaces = new SortedDictionary<int, string>();
        var zoneAdd = new SortedDictionary<int, string>(); var instAdd = new SortedDictionary<int, string>(); var extra = new List<int>();
        int links = 0, withP = 0;
        foreach (var kv in drop.OrderBy(x => x.Key)) {
            int npc = kv.Key;
            if (!ours(npc) || cre.ContainsKey(npc)) continue;
            var parts = new List<string>();
            foreach (var l in kv.Value.OrderByDescending(x => x.Value).ThenBy(x => x.Key)) {
                if (discoveryItem(l.Key)) continue;
                if (l.Value <= 0 && noise(l.Key)) continue;
                parts.Add(l.Key + ":" + quality(l.Key) + ":" + Pct(l.Value) + ":F" + (world.Contains(l.Key) ? "W" : questMark(l.Key)) + few("c" + npc, l.Key, l.Value));
                usedItems.Add(l.Key); links++; if (l.Value > 0) withP++;
            }
            if (parts.Count == 0) continue;
            newCre[npc] = string.Join(";", parts);
            extra.Add(npc);
            List<string> f;
            if (npcs.TryGetValue(npc, out f)) {
                if (Str(f, 0) != null && !cn.ContainsKey(npc)) newCn[npc] = Str(f, 0);
                // { name, title or nil, lowest level, highest level, rank }
                int lo = Num(f, 2), hi = Num(f, 3), rank = Num(f, 4);
                if (lo >= 1 && lo <= 100 && !info.ContainsKey(npc)) newInfo[npc] = "0:" + lo + ":" + (hi >= lo && hi <= 100 ? hi : lo) + ":" + (rank >= 0 && rank <= 4 ? rank : 0);
            }
            newRoles[npc] = "L";
        }
        // where they are
        var spm = fdb["spm"].GroupBy(x => x.Key).ToDictionary(g => g.Key, g => g.First().Value);
        // vendors and quest givers the Classic data does not name: their name too
        var also = people.Keys.Where(x => !extra.Contains(x) && !cn.ContainsKey(x)).ToList();
        // and those who take back Forever's quests without giving any
        foreach (var r in fdb["qe"]) { int q; if (!int.TryParse(r.Key, out q) || !newQuests.ContainsKey(q)) continue; foreach (Match m in Regex.Matches(r.Value, "c(\\d+)")) { int n = int.Parse(m.Groups[1].Value); if (!extra.Contains(n) && !cn.ContainsKey(n) && !also.Contains(n)) also.Add(n); } }
        foreach (var n in also) { List<string> f; if (npcs.TryGetValue(n, out f) && Str(f, 0) != null) newCn[n] = Str(f, 0); }
        foreach (var npc in extra.Concat(also)) {
            var tokens = new List<string>(); int map;
            if (inDungeon.TryGetValue(npc, out map)) { tokens.Add("I" + map); if (extra.Contains(npc)) instAdd[map] = (instAdd.ContainsKey(map) ? instAdd[map] + "," : "") + npc; }
            string body;
            if (spm.TryGetValue("c" + npc, out body)) {
                var spots = new List<string>();
                foreach (Match m in Regex.Matches(body, "\\[(\\d+)\\]=\\{([\\d,]*)\\}")) {
                    int ui = int.Parse(m.Groups[1].Value); var v = m.Groups[2].Value.Split(',').Where(x => x != "").Select(int.Parse).ToArray(); var xy = new List<string>();
                    for (int i = 0; i + 1 < v.Length && xy.Count < 8; i += 2) if (v[i] <= 1000 && v[i + 1] <= 1000) xy.Add(v[i] + "," + v[i + 1]);
                    if (xy.Count == 0) continue;
                    spots.Add(ui + ":" + string.Join(";", xy));
                    if (map == 0) {
                        int area; string tok = areaOfUi.TryGetValue(ui, out area) ? "A" + area : "U" + ui;
                        if (!tokens.Contains(tok)) tokens.Add(tok);
                        if (area != 0 && newCre.ContainsKey(npc)) zoneAdd[area] = (zoneAdd.ContainsKey(area) ? zoneAdd[area] + "," : "") + npc;
                    }
                }
                if (spots.Count > 0) newSpots[npc] = string.Join("|", spots);
            }
            if (tokens.Count > 0) newPlaces[npc] = string.Join(",", tokens.Take(3)) + (tokens.Count > 3 ? "+" + (tokens.Count - 3) : "");
        }
        log.AppendLine("Forever creatures: " + newCre.Count + " (" + links + " links, " + withP + " with a chance), levels " + newInfo.Count + ", names " + newCn.Count + ", on a map " + newSpots.Count + ", in a new dungeon " + instAdd.Values.Sum(x => x.Split(',').Length));

        // 2. Forever's items on Classic's creatures; Classic's items another independent source confirms
        var add = new SortedDictionary<int, string>(); int aNew = 0, aNewP = 0, aOld = 0;
        // 3. chances that are wrong
        var fix = new SortedDictionary<int, string>(); int fSure = 0, fDoubt = 0, fShared = 0; var show = new List<string>();
        foreach (var kv in cre.OrderBy(x => x.Key)) {
            int npc = kv.Key; Dictionary<int, double> d; if (!drop.TryGetValue(npc, out d)) continue;
            var b = Lff.Decode(kv.Value, refs); var parts = new List<string>(); var fixes = new List<string>();
            foreach (var l in d.OrderByDescending(x => x.Value).ThenBy(x => x.Key)) {
                if (b.ContainsKey(l.Key) || discoveryItem(l.Key)) continue;
                double w = Lff.Get(wh, npc, l.Key);
                if (l.Key >= ITEM_FROM) {
                    if (l.Value <= 0 && noise(l.Key)) continue;
                    parts.Add(l.Key + ":" + quality(l.Key) + ":" + Pct(l.Value) + ":F" + (world.Contains(l.Key) ? "W" : questMark(l.Key)) + few("c" + npc, l.Key, l.Value)); aNew++; if (l.Value > 0) aNewP++; usedItems.Add(l.Key);
                } else if (!world.Contains(l.Key) && l.Value >= 0.01 && w >= 0.01 && Lff.Near(l.Value, w, 1.5)) {
                    parts.Add(l.Key + ":" + quality(l.Key) + ":" + Pct(l.Value) + ":X"); aOld++; usedItems.Add(l.Key);
                }
            }
            if (parts.Count > 0) add[npc] = string.Join(";", parts);
            foreach (var l in b) {
                if (l.Value.World || l.Value.V) continue;
                double f = Lff.Get(drop, npc, l.Key), w = Lff.Get(wh, npc, l.Key), bp = l.Value.P;
                // a chance seen on a handful of loots may be near Wowhead's by luck
                bool sure = !l.Value.Unsure && !l.Value.Quest && f > 0 && few("c" + npc, l.Key, f) == "" && w > 0 && bp >= 0.01 && Lff.Near(f, w, 1.3) && !Lff.Near(bp, f, 3);
                bool doubt = l.Value.Unsure && bp >= 0.9 && f > 0 && f < 0.9;
                if (!sure && !doubt) continue;
                // only an entry of its own, written once: a shared table is not this creature's alone
                var m = Regex.Matches(kv.Value, "(?:^|;)" + l.Key + ":\\d:[\\d.]+(:[^;]*)?(?=;|$)");
                if (m.Count != 1) { fShared++; continue; }
                fixes.Add(l.Key + ":" + Pct(f) + (sure ? "" : ":U")); if (sure) fSure++; else fDoubt++;
                if (sure && show.Count < 12) show.Add((cn.ContainsKey(npc) ? cn[npc] : "#" + npc) + " / " + (inm.ContainsKey(l.Key) ? inm[l.Key] : "#" + l.Key) + ": " + Pct(bp) + " -> " + Pct(f) + " (Wowhead " + Pct(w) + ")");
            }
            if (fixes.Count > 0) fix[npc] = string.Join(";", fixes);
        }
        log.AppendLine("on Classic's creatures: Forever items " + aNew + " (" + aNewP + " with a chance), Classic items confirmed by Wowhead " + aOld);
        log.AppendLine("chances corrected: " + fSure + " confirmed by Wowhead, " + fDoubt + " that were doubtful; left alone in shared tables: " + fShared);
        foreach (var x in show) log.AppendLine("   " + x);

        // 4. objects and containers
        var newObj = new SortedDictionary<int, string>(); var newOl = new SortedDictionary<int, string>(); var newOn = new SortedDictionary<int, string>(); var newCon = new SortedDictionary<int, string>();
        foreach (var kv in odrop) {
            if (objLoot.Contains(kv.Key) || !kv.Value.Keys.Any(x => x >= ITEM_FROM)) continue;
            var parts = kv.Value.Where(x => !discoveryItem(x.Key) && (x.Value > 0 || x.Key >= ITEM_FROM)).OrderByDescending(x => x.Value).ThenBy(x => x.Key).Select(x => { usedItems.Add(x.Key); return x.Key + ":" + quality(x.Key) + ":" + Pct(x.Value) + ":F" + few("o" + kv.Key, x.Key, x.Value); }).ToList();
            if (parts.Count == 0) continue;
            newObj[kv.Key] = string.Join(";", parts); newOl[kv.Key] = kv.Key.ToString();
            List<string> f; if (objs.TryGetValue(kv.Key, out f) && Str(f, 0) != null && !on.ContainsKey(kv.Key)) newOn[kv.Key] = Str(f, 0);
        }
        foreach (var kv in idrop) {
            if (kv.Key < ITEM_FROM || con.ContainsKey(kv.Key)) continue;
            var parts = kv.Value.Where(x => !discoveryItem(x.Key) && x.Value > 0).OrderByDescending(x => x.Value).ThenBy(x => x.Key).Select(x => { usedItems.Add(x.Key); return x.Key + ":" + quality(x.Key) + ":" + Pct(x.Value) + ":F" + few("i" + kv.Key, x.Key, x.Value); }).ToList();
            if (parts.Count > 0) { newCon[kv.Key] = string.Join(";", parts); usedItems.Add(kv.Key); }
        }
        // skinning of Forever's creatures
        var newSkin = new SortedDictionary<int, string>(); var newSkinOf = new SortedDictionary<int, string>();
        foreach (var kv in skin) {
            if (!ours(kv.Key)) continue;
            var parts = kv.Value.Where(x => x.Value > 0 && !discoveryItem(x.Key)).OrderByDescending(x => x.Value).Select(x => { usedItems.Add(x.Key); return x.Key + ":" + quality(x.Key) + ":" + Pct(x.Value) + ":F"; }).ToList();
            if (parts.Count > 0) { newSkin[kv.Key] = string.Join(";", parts); newSkinOf[kv.Key] = kv.Key.ToString(); }
        }
        foreach (var o in objectGivers) { List<string> f; if (!on.ContainsKey(o) && !newOn.ContainsKey(o) && objs.TryGetValue(o, out f) && Str(f, 0) != null) newOn[o] = Str(f, 0); }
        var newIn = new SortedDictionary<int, string>();
        foreach (var it in usedItems) { List<string> f; if (!inm.ContainsKey(it) && items.TryGetValue(it, out f) && Str(f, 0) != null) newIn[it] = Str(f, 0); }
        log.AppendLine("objects " + newObj.Count + ", containers " + newCon.Count + ", skinned creatures " + newSkin.Count + ", item names " + newIn.Count);

        // 5. the new dungeons
        var newMaps = new SortedDictionary<int, string>(); var newEnt = new SortedDictionary<int, string>();
        foreach (var r in fdb["dng"]) {
            int area, map; if (!int.TryParse(r.Key, out area) || !DUNGEONS.TryGetValue(area, out map)) continue;
            var f = Fields(r.Value); if (Str(f, 0) == null) continue;
            newMaps[map] = (RAIDS.Contains(map) ? "2:" : "1:") + Str(f, 0);
            var e = Regex.Match(r.Value, "\\{(\\d+),(\\d+),(\\d+)[,}]"); // its first way in
            if (e.Success) newEnt[map] = e.Groups[1].Value + "," + (int.Parse(e.Groups[2].Value) / 1000.0).ToString("0.###", I) + "," + (int.Parse(e.Groups[3].Value) / 1000.0).ToString("0.###", I);
        }
        log.AppendLine("chances that rest on fewer than " + THIN + " loots: " + thins);
        log.AppendLine("new dungeons and raids " + newMaps.Count + ", with their entrance " + newEnt.Count + ", with creatures " + instAdd.Count);

        var sb = new StringBuilder();
        sb.Append("-- Generated by tools/build_forever.ps1, do not edit.\n");
        sb.Append("-- What WoW Forever adds to the Classic data: its creatures, items, chests and\n-- dungeons, and the Classic chances Wowhead's figures show wrong.\n");
        sb.Append("-- From forever-db " + version + " by Fatedfr (GPL-3.0, https://github.com/foreverfraddons/forever-db),\n-- changed: filtered and put in this addon's format. Its sources and their\n-- licences: CREDITS.md and the Licenses folder.\n");
        sb.Append("local _, ns = ...\nlocal d = ns.data\n");
        sb.Append("d.foreverSource = \"forever-db " + version + "\"\nd.foreverBuilt = \"" + built + "\"\n\n");
        sb.Append("local function put(name, rows)\n    d[name] = d[name] or {}\n    local t = d[name]\n    for k, v in pairs(rows) do\n        if t[k] == nil then t[k] = v end\n    end\nend\n\n");
        sb.Append("-- after what the Classic data lists there\nlocal function append(name, rows, sep)\n    d[name] = d[name] or {}\n    local t = d[name]\n    for k, v in pairs(rows) do t[k] = t[k] and (t[k] .. sep .. v) or v end\nend\n\n");
        Out(sb, "creatures", newCre, true); Out(sb, "npcInfo", newInfo, true); Out(sb, "creatureNames", newCn, true); Out(sb, "npcRoles", newRoles, true);
        Out(sb, "npcSpots", newSpots, true); Out(sb, "npcPlaces", newPlaces, true); Out(sb, "itemNames", newIn, true);
        Out(sb, "objects", newObj, true); Out(sb, "objectLoot", newOl, false); Out(sb, "objectNames", newOn, true); Out(sb, "containers", newCon, true);
        Out(sb, "skinning", newSkin, true); Out(sb, "npcSkinning", newSkinOf, false); Out(sb, "maps", newMaps, true); Out(sb, "instanceEntrance", newEnt, true);
        Action<string, SortedDictionary<int, string>> app = (n, rows) => { sb.Append("append(\"" + n + "\", {\n"); foreach (var r in rows) sb.Append("[" + r.Key + "]=\"" + r.Value + "\",\n"); sb.Append("}, \",\")\n"); };
        app("zoneNpcs", zoneAdd); app("instanceNpcs", instAdd); app("itemVendors", vAdd); app("itemQuests", iqAdd); app("questItems", qiAdd);
        Out(sb, "quests", newQuests, true);
        sb.Append("-- what people do: V sells, Q gives quests, after what the Classic data says\ndo\n    local t = d.npcRoles\n    for npc, s in pairs({\n"); foreach (var r in people) sb.Append("[" + r.Key + "]=\"" + r.Value + "\",\n"); sb.Append("}) do\n        local has = t[npc] or \"\"\n        for c in s:gmatch(\".\") do\n            if not has:find(c, 1, true) then has = has .. c end\n        end\n        t[npc] = has\n    end\nend\n");
        sb.Append("d.foreverNpcs = {" + string.Join(",", extra) + "}\n\n");
        sb.Append("-- items added to creatures of the Classic data\nlocal added = {\n"); foreach (var r in add) sb.Append("[" + r.Key + "]=\"" + r.Value + "\",\n"); sb.Append("}\n");
        sb.Append("-- chances of the Classic data that were wrong: \"item:chance;...\", a \":U\"\n-- after those that are more likely but not confirmed\nlocal fixed = {\n"); foreach (var r in fix) sb.Append("[" + r.Key + "]=\"" + r.Value + "\",\n"); sb.Append("}\n");
        sb.Append("\nfor _, name in ipairs({ \"creatures\", \"creaturesHorde\" }) do\n    local t = d[name] or {}\n    for npc, s in pairs(added) do\n        if t[npc] then t[npc] = t[npc] .. \";\" .. s end\n    end\n    for npc, list in pairs(fixed) do\n        for item, p, doubt in list:gmatch(\"(%d+):([%d%.]+):?(U?)\") do\n            local s = t[npc] and (\";\" .. t[npc]) or nil\n            -- its chance, marked \"X\" (from another source)\n            local n = s and s:gsub(\"(;\" .. item .. \":%d:)[%d%.]+(:?)([^;]*)\", function(head, _, flags)\n                flags = flags:gsub(\"[UX]\", \"\")\n                return head .. p .. \":\" .. flags .. doubt .. \"X\"\n            end, 1)\n            if n then t[npc] = n:sub(2) end\n        end\n    end\nend\n");
        File.WriteAllText(Path.Combine(data, "Forever.lua"), sb.ToString(), new UTF8Encoding(false));
        log.AppendLine("Data/Forever.lua: " + (sb.Length / 1024) + " KB");
        return log.ToString();
    }
}
