// The bench without a browser: node lancer.mjs [batch...]  (all of them, or the
// ones named; "syntax" checks the Lua 5.1 syntax). Fails when a test does.
//   --addon <folder>   another copy of the addon (its .toc: the only one)
//   --together 3       that many batches at the same time
//   --new-data         the data changed: the pages may say something else, not
//                      much less; what they say now becomes the reference
// Lua itself is fengari, the one bench/index.html uses: read from the same
// address, checked, kept in memory only and shut in a context of its own.
import { readFileSync, readdirSync, existsSync, writeFileSync } from 'node:fs';
import { createHash } from 'node:crypto';
import { spawn } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import path from 'node:path';
import vm from 'node:vm';

const HERE = path.dirname(fileURLToPath(import.meta.url));
const LIBS = {
  fengari: ['fengari-web@0.1.4/dist/fengari-web.js', '++oO5LLjiED5awPrfuFirjkRJ98m/M0ACiuHVlNcgYY='],
  luaparse: ['luaparse@0.3.1/luaparse.js', 'HHCUCm5GvmPITChQNpJXFfEQvwbL8FiSI3L7XJ0GCyc='],
};
const PAGES = path.join(HERE, 'bench', 'regress.txt'); // what the pages said when last looked at: lines and hash
const NEEDS_EXT = ['tests3', 'tests4']; // other authors' files (prepare.ps1 -Ext), never published
const BATCH = {
  switch: [['mock', 'switch_src', 'switch_test']],
  regress: [['mock', 'regress'], { skip: /^Data\/Forever\.lua$/ }],
  tests3: [['mock', 'skip', 'tests3'], { ext: true }],
  tests4: [['mock', 'skip', 'tests4'], { ext: true }],
};

const args = process.argv.slice(2), names = [];
let addon = path.join(HERE, '..', 'LootTrailForever_Dev'), together = 1, newData = false;
while (args.length) {
  const a = args.shift();
  if (a === '--addon') addon = path.resolve(args.shift());
  else if (a === '--together') together = +args.shift();
  else if (a === '--new-data') newData = true;
  else names.push(a);
}

const bench = f => readFileSync(path.join(HERE, 'bench', f));
const toc = readdirSync(addon).find(f => f.endsWith('.toc'));
const files = readFileSync(path.join(addon, toc), 'utf8').split(/\r?\n/).map(s => s.trim())
  .filter(s => s && !s.startsWith('#')).map(s => s.replace(/\\/g, '/'));

async function lib(name) {
  const [file, hash] = LIBS[name];
  const r = await fetch('https://cdn.jsdelivr.net/npm/' + file);
  if (!r.ok) throw new Error(file + ' ' + r.status);
  const code = Buffer.from(await r.arrayBuffer());
  const got = createHash('sha256').update(code).digest('base64');
  if (got !== hash) throw new Error(file + ' is not the one expected: ' + got);
  const box = vm.createContext({ console: { log() {}, error() {} }, Uint8Array, TextEncoder, TextDecoder, setTimeout, performance });
  box.window = box.self = box.globalThis = box;
  vm.runInContext(code.toString('utf8'), box, { filename: file });
  return box[name];
}

async function syntax() {
  const P = await lib('luaparse'), out = [];
  for (const f of files) {
    if (f.startsWith('Data/')) continue;
    try { P.parse(readFileSync(path.join(addon, f), 'utf8'), { luaVersion: '5.1' }); } catch (e) { out.push('FAIL ' + f + ': ' + e.message); }
  }
  return out.length ? out.join('\n') : 'syntax ok (Lua 5.1)';
}

async function run(name) {
  const F = await lib('fengari'), { lua, lauxlib, lualib, to_luastring: to } = F;
  const [scripts, o = {}] = BATCH[name] || [['mock', name]];
  const L = lauxlib.luaL_newstate(), lines = [];
  lualib.luaL_openlibs(L);
  lua.lua_pushcfunction(L, L => {
    const n = lua.lua_gettop(L), a = [];
    for (let i = 1; i <= n; i++) { a.push(F.to_jsstring(lauxlib.luaL_tolstring(L, i))); lua.lua_pop(L, 1); }
    lines.push(a.join('\t'));
    return 0;
  });
  lua.lua_setglobal(L, to('print'));
  const put = (table, key, data) => {
    lua.lua_pushlstring(L, data, data.length);
    lua.lua_setfield(L, table, to(key));
  };
  lua.lua_newtable(L); // FILES
  lua.lua_newtable(L); // ORDER
  let i = 0;
  for (const f of files) {
    if (o.skip && o.skip.test(f)) continue;
    put(-3, f, readFileSync(path.join(addon, f)));
    lua.lua_pushstring(L, to(f));
    lua.lua_rawseti(L, -2, ++i);
  }
  lua.lua_setglobal(L, to('ORDER'));
  lua.lua_setglobal(L, to('FILES'));
  lua.lua_newtable(L);
  if (o.ext) for (const f of readdirSync(path.join(HERE, 'bench', 'ext'))) if (/\.(lua|txt)$/.test(f)) put(-2, f, bench('ext/' + f));
  lua.lua_setglobal(L, to('EXT'));
  for (const s of scripts) {
    const b = bench(s + '.lua');
    let st = lauxlib.luaL_loadbuffer(L, b, b.length, to('@bench/' + s + '.lua'));
    if (st === lua.LUA_OK) {
      lua.lua_getglobal(L, to('debug')); lua.lua_getfield(L, -1, to('traceback')); lua.lua_remove(L, -2);
      lua.lua_insert(L, -2);
      st = lua.lua_pcall(L, 0, 0, -2);
    }
    if (st !== lua.LUA_OK) { lines.push('ERROR ' + F.to_jsstring(lua.lua_tostring(L, -1))); break; }
  }
  return lines.join('\n');
}

// what a batch says at its end: "passed 12, failed 0", "PASS 12  FAIL 0"
function verdict(name, text) {
  if (name === 'regress') {
    const now = text.replace(/\s+/g, ' ').replace(/\.0\b/g, '').match(/lines (\d+) hash \d+/);
    const then = readFileSync(PAGES, 'utf8').trim();
    if (!now || /^ERROR/m.test(text)) return false;
    if (now[0] === then) return true;
    if (!newData || now[1] < then.split(' ')[1] * 0.98) return false;
    writeFileSync(PAGES, now[0] + '\n');
    return true;
  }
  if (name === 'syntax') return !/FAIL/.test(text);
  return /failed 0\b|FAIL 0\b|\b0 failed/.test(text) && !/^ERROR|^\s*FAIL(?! 0)/m.test(text);
}
const useful = text => text.split('\n').filter(l => /FAIL|ERROR|rror:|passed|PASS \d|^lines|syntax/.test(l)).slice(0, 40).join('\n');

process.on('uncaughtException', e => { console.log('ERROR ' + String(e && e.stack || e).slice(-1500)); process.exit(1); });
if (names.length === 1) {
  const n = names[0], text = n === 'syntax' ? await syntax() : await run(n);
  if (process.env.BENCH_ALL) console.log(text);
  console.log(useful(text) || text.slice(-2000));
  process.exitCode = verdict(n, text) ? 0 : 1;
} else {
  const ext = existsSync(path.join(HERE, 'bench', 'ext', 'FDB.lua'));
  const all = names.length ? names : ['syntax', 'switch', 'regress', 'upgrade', ...readdirSync(path.join(HERE, 'bench'))
    .filter(f => /^(tests|upgrade)\d*\.lua$/.test(f)).map(f => f.slice(0, -4))].filter((n, i, t) => t.indexOf(n) === i && (ext || !NEEDS_EXT.includes(n)));
  const bad = [], start = Date.now();
  async function next() {
    for (let n; (n = all.shift());) {
      const t = Date.now();
      const [code, text] = await new Promise(done => {
        const p = spawn(process.execPath, [fileURLToPath(import.meta.url), n, '--addon', addon, ...(newData ? ['--new-data'] : [])]);
        let out = '';
        p.stdout.on('data', d => { out += d; });
        p.stderr.on('data', d => { out += d; });
        p.on('close', c => done([c, out]));
      });
      if (code) bad.push(n);
      console.log(`${code ? 'FAIL' : 'ok  '} ${n.padEnd(10)} ${((Date.now() - t) / 1000).toFixed(1)} s  ${(code ? '\n' + text : text.trim().split('\n').pop()).trim()}`);
    }
  }
  await Promise.all(Array.from({ length: together }, next));
  console.log(`${bad.length ? 'FAILED: ' + bad.join(', ') : 'all passed'}, ${Math.round((Date.now() - start) / 1000)} s`);
  process.exitCode = bad.length ? 1 : 0;
}
