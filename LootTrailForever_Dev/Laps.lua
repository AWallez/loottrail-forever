local _, ns = ...

-- The laps of a farm route (Routes.lua): how many times the player went round
-- while recording, how long a lap takes, and the one way that stands for all
-- of them and for the bits of way he walked besides (P.Merge). Nothing but
-- places and times here.
--
-- What he walked is a trace, all of it, second laps too: { map, x = {}, y =
-- {}, t = {} (seconds recorded), cuts = { [i] = true } (not walked from the
-- step before) }, kept with the recording. A step that comes back on older
-- ones in the same direction is that far behind them: the lap's length is the
-- middle one of those, so that a corridor taken twice a lap, or a crossing,
-- does not count as a lap.

local P = {}
ns.Laps = P

local GATE = 25              -- yards: back at the same place
local HOME = 40              -- yards: he stops back where he began
local MIN_LAP, AWAY = 150, 60 -- a lap is longer than that, and goes farther than that
local NEAR_LAP = { 0.55, 1.8 } -- of the usual length: still a lap
local FOLLOW = 4             -- steps in a row on the old ones: he does go round again
local CUT = 40               -- yards at once: not walked
local MAX_STEPS = 15000
local AGREE = 18             -- yards: two laps take the same way there
local MAX_LAPS = 12          -- the last ones: those the way is made of
local BAND = 0.15            -- of a lap: how far ahead or behind the same place is looked for
local STEP, FIND = 7, 40     -- yards: between two places of a way; how far one is looked for
local SIDE = 20              -- farther than that from the way: he is off it
local SHORT = 60             -- back on the way this near where he left it: there and back
local ASIDE = 40             -- a bit of way elsewhere is longer than that
local DETOUR, OF_LAP = 150, 0.25 -- how much longer a lap may get for a thing: yards, or its share
local FED, OF_FED = 300, 0.5 -- the same for what a bit of way leads to: walked to show it

local floor, sqrt, min, max = math.floor, math.sqrt, math.min, math.max

function P.New(map) return { map = map, x = {}, y = {}, t = {}, cuts = {} } end

-- As saved: whole, or nil.
function P.Check(T)
    if type(T) ~= "table" or type(T.x) ~= "table" or type(T.y) ~= "table" or type(T.t) ~= "table" then return nil end
    if #T.x ~= #T.y or #T.x ~= #T.t or type(T.map) ~= "number" then return nil end
    for i = 1, #T.x do
        if type(T.x[i]) ~= "number" or type(T.y[i]) ~= "number" or type(T.t[i]) ~= "number" then return nil end
    end
    if type(T.cuts) ~= "table" then T.cuts = {} end
    return T
end

-- What is worked out of a trace, step by step: along[i] (yards walked), prev[i]
-- (the same place a lap before), the steps by squares, their directions.
local states = setmetatable({}, { __mode = "k" })
local function square(x, y) return floor(x / GATE + 5000) * 1e5 + floor(y / GATE + 5000) end

local function feed(S, T, i)
    local X, Y, along = T.x, T.y, S.along
    local x, y = X[i], Y[i]
    along[i] = i > 1 and along[i - 1] + (T.cuts[i] and 0 or sqrt((x - X[i - 1]) ^ 2 + (y - Y[i - 1]) ^ 2)) or 0
    local b = i
    while b > 1 and not T.cuts[b] and along[i] - along[b] < 12 do b = b - 1 end
    local hx, hy = x - X[b], y - Y[b]
    local h = sqrt(hx * hx + hy * hy)
    if h > 1 then S.hx[i], S.hy[i] = hx / h, hy / h else S.hx[i], S.hy[i] = 0, 0 end
    local function older(fn)
        for sx = -1, 1 do
            for sy = -1, 1 do
                for _, j in ipairs(S.grid[square(x + sx * GATE, y + sy * GATE)] or {}) do
                    if along[i] - along[j] < MIN_LAP then break end
                    local d = (X[j] - x) ^ 2 + (Y[j] - y) ^ 2
                    if d <= GATE * GATE and S.hx[j] * S.hx[i] + S.hy[j] * S.hy[i] >= 0.3 then fn(j, d) end
                end
            end
        end
    end
    -- the last time there, then the nearest step of that time
    local last, best, who = nil, math.huge, nil
    older(function(j) if not last or along[j] > last then last = along[j] end end)
    if last then
        older(function(j, d) if last - along[j] < 60 and d < best then best, who = d, j end end)
        local far = 0
        for k = who, i, max(1, floor((i - who) / 16)) do far = max(far, (X[k] - x) ^ 2 + (Y[k] - y) ^ 2) end
        if far >= AWAY * AWAY then
            S.prev[i] = who
            S.lags[#S.lags + 1] = along[i] - along[who]
        end
    end
    local k = square(x, y)
    S.grid[k] = S.grid[k] or {}
    table.insert(S.grid[k], i)
    S.n = i
end

local function state(T)
    local S = states[T]
    if not S or S.n > #T.x then
        S = { n = 0, along = {}, prev = {}, lags = {}, grid = {}, hx = {}, hy = {} }
        states[T] = S
    end
    for i = S.n + 1, #T.x do feed(S, T, i) end
    return S
end

-- One more step. t: the seconds recorded so far.
function P.Add(T, x, y, t)
    local n = #T.x
    if n >= MAX_STEPS then return end
    local d = n > 0 and sqrt((x - T.x[n]) ^ 2 + (y - T.y[n]) ^ 2) or 0
    if n > 0 and d < 3 then return end
    n = n + 1
    T.x[n], T.y[n], T.t[n] = floor(x * 10 + 0.5) / 10, floor(y * 10 + 0.5) / 10, floor(t * 10 + 0.5) / 10
    if d > CUT then T.cuts[n] = true end
end

local function append(T, x, y, t, cut)
    local n = #T.x + 1
    T.x[n], T.y[n], T.t[n], T.cuts[n] = x, y, t, cut or nil
end
local function refill(T, S)
    for _, k in ipairs({ "x", "y", "t", "cuts" }) do T[k] = S[k] end
    states[T] = nil
end
-- far from the last step kept: he did not walk there from it
local function apart(T, x, y)
    local n = #T.x
    return n > 0 and (x - T.x[n]) ^ 2 + (y - T.y[n]) ^ 2 > CUT * CUT
end

-- The steps between two times, taken out: what comes after follows from there.
function P.Take(T, from, to)
    local piece, kept, after = P.New(T.map), P.New(T.map), false
    for i = 1, #T.x do
        local x, y, t = T.x[i], T.y[i], T.t[i]
        if t <= from then
            append(kept, x, y, t, T.cuts[i])
        elseif t <= to then
            append(piece, x, y, t, T.cuts[i])
        else
            append(kept, x, y, t - (to - from), after and T.cuts[i] or not after and apart(kept, x, y))
            after = true
        end
    end
    refill(T, kept)
    return piece
end
-- And put back there.
function P.Put(T, from, to, piece)
    local all, after = P.New(T.map), false
    local function put()
        for i = 1, #piece.x do append(all, piece.x[i], piece.y[i], piece.t[i], piece.cuts[i]) end
        after = true
    end
    for i = 1, #T.x do
        local x, y, t = T.x[i], T.y[i], T.t[i]
        if t <= from then
            append(all, x, y, t, T.cuts[i])
        else
            local first = not after
            if first then put() end
            append(all, x, y, t + (to - from), first and apart(all, x, y) or not first and T.cuts[i])
        end
    end
    if not after then put() end
    refill(T, all)
end

-- The step he was at, at a time: the last one before it (0: none yet).
function P.At(T, t)
    local lo, hi = 0, #T.x
    while lo < hi do
        local mid = floor((lo + hi + 1) / 2)
        if T.t[mid] <= t then lo = mid else hi = mid - 1 end
    end
    return lo
end

-- The laps made so far, or nil: { laps = { { a, b (steps), len, time } }, len
-- (the usual one), time (of one, on average), first, last (steps) }. Those
-- cut short by a death or a flight do not count. over: he stops here, and if
-- that is where he began, the last one is whole.
function P.Read(T, over)
    local S = state(T)
    local gates, usual
    if #S.lags >= FOLLOW then gates, usual = P.Gates(T, S) end
    if over and S.n > 3 then
        local n, g, far = S.n, gates and gates[#gates] or 1, 0
        for k = g, n do far = max(far, (T.x[k] - T.x[g]) ^ 2 + (T.y[k] - T.y[g]) ^ 2) end
        local len = S.along[n] - S.along[g]
        if (T.x[n] - T.x[g]) ^ 2 + (T.y[n] - T.y[g]) ^ 2 <= HOME * HOME and far >= AWAY * AWAY
            and len >= max(MIN_LAP, gates and usual * NEAR_LAP[1] or 0) then
            if not gates then gates, usual = { g }, len end
            gates[#gates + 1] = n
        end
    end
    if not gates then return nil end
    local along = S.along
    local out = { laps = {}, first = gates[1], last = gates[#gates], len = usual }
    local time = 0
    for k = 2, #gates do
        local a, b, whole = gates[k - 1], gates[k], true
        for i = a + 1, b do if T.cuts[i] then whole = false end end
        if whole and b > a + 2 then
            local lap = { a = a, b = b, len = along[b] - along[a], time = T.t[b] - T.t[a] }
            out.laps[#out.laps + 1] = lap
            time = time + lap.time
        end
    end
    if #out.laps == 0 then return nil end
    out.time = time / #out.laps
    out.tail = along[S.n] - along[out.last] -- walked since
    return out
end

-- The steps where a lap ends and the next begins, or nil; the usual length.
function P.Gates(T, S)
    local lags = {}
    for i = 1, #S.lags, floor(#S.lags / 1500) + 1 do lags[#lags + 1] = S.lags[i] end
    table.sort(lags)
    local usual = lags[floor(#lags / 2) + 1]
    local lo, hi = usual * NEAR_LAP[1], usual * NEAR_LAP[2]
    local along, gates, run, from = S.along, nil, 0, nil
    for i = 1, S.n do
        local j = S.prev[i]
        local lag = j and along[i] - along[j]
        if lag and lag >= lo and lag <= hi and (not gates or j >= gates[#gates]) then
            run = run + 1
            if run == 1 then from = i end
            if run == FOLLOW then
                local p = S.prev[from]
                if not gates then
                    gates = { p, from }
                else
                    -- he may join the way of the lap before past its start
                    local late = along[p] - along[gates[#gates]]
                    if late > 0.4 * usual then break end
                    local k = from
                    while k > gates[#gates] + 1 and along[k - 1] >= along[from] - late do k = k - 1 end
                    -- every lap begins at the first one's place, if he passed by
                    local g, best, here = gates[1], AGREE * AGREE, along[k]
                    for q = i, gates[#gates] + 1, -1 do
                        if along[q] < here - BAND * usual then break end
                        local d = (T.x[q] - T.x[g]) ^ 2 + (T.y[q] - T.y[g]) ^ 2
                        if d < best and S.hx[q] * S.hx[g] + S.hy[q] * S.hy[g] >= 0.3 then best, k = d, q end
                    end
                    gates[#gates + 1] = k
                end
            end
        else
            run = 0
        end
    end
    return gates, usual
end

-- Where a step was in its lap, from 0 to 1; or nil.
function P.Where(T, read, i)
    local along = state(T).along
    for _, l in ipairs(read.laps) do
        if i >= l.a and i <= l.b then return (along[i] - along[l.a]) / l.len end
    end
end

-- A lap as n places as far from each other, back at the first after the last,
-- with the direction it goes in there.
local function even(X, Y, n)
    local len = { 0 }
    for i = 2, #X do len[i] = len[i - 1] + sqrt((X[i] - X[i - 1]) ^ 2 + (Y[i] - Y[i - 1]) ^ 2) end
    local out, k, all = { x = {}, y = {}, len = len[#X] }, 1, len[#X]
    for s = 1, n do
        local at = (s - 1) / n * all
        while k < #X - 1 and len[k + 1] < at do k = k + 1 end
        local step = len[k + 1] - len[k]
        local f = step > 0 and (at - len[k]) / step or 0
        out.x[s], out.y[s] = X[k] + (X[k + 1] - X[k]) * f, Y[k] + (Y[k + 1] - Y[k]) * f
    end
    out.gap = sqrt((X[#X] - X[1]) ^ 2 + (Y[#X] - Y[1]) ^ 2)
    out.hx, out.hy = {}, {}
    for s = 1, n do
        local a, b = (s - 2) % n + 1, s % n + 1
        out.hx[s], out.hy[s] = out.x[b] - out.x[a], out.y[b] - out.y[a]
    end
    return out
end

-- He went back on his steps, then on again: that is not the way. A detour is
-- kept: it goes where the rest of the way does not.
local function straighten(out)
    local i = 1
    while i < #out - 5 do
        local cut
        local ax, ay = out[i + 1][1] - out[i][1], out[i + 1][2] - out[i][2]
        for j = min(i + 45, #out - 1), i + 4, -1 do
            local d = (out[j][1] - out[i][1]) ^ 2 + (out[j][2] - out[i][2]) ^ 2
            if d < 81 and ax * (out[j + 1][1] - out[j][1]) + ay * (out[j + 1][2] - out[j][2]) > 0 then
                cut = j
                for k = i + 1, j - 1 do
                    local near
                    for q = j, min(j + 45, #out) do
                        if (out[q][1] - out[k][1]) ^ 2 + (out[q][2] - out[k][2]) ^ 2 < 196 then near = true break end
                    end
                    if not near then cut = nil break end
                end
                if cut then break end
            end
        end
        if cut then
            local left = {}
            for k = 1, #out do if k <= i or k > cut then left[#left + 1] = out[k] end end
            for k = #out, 1, -1 do out[k] = left[k] end
        end
        i = i + 1
    end
end

-- The middle of three laps then of two makes a small step: rounded off.
local function soften(out)
    local m = #out
    for _ = 1, 2 do
        local soft = {}
        for i, p in ipairs(out) do
            local a, b = out[(i - 2) % m + 1], out[i % m + 1]
            soft[i] = { (a[1] + 2 * p[1] + b[1]) / 4, (a[2] + 2 * p[2] + b[2]) / 4 }
        end
        out = soft
    end
    return out
end

-- ---- a way as places STEP yards from each other: q.dots = { { x, y } }

local function dotsOf(q)
    local X, Y, out, left, len = q.x, q.y, { { q.x[1], q.y[1] } }, STEP, 0
    for i = 2, #X do
        local dx, dy = X[i] - X[i - 1], Y[i] - Y[i - 1]
        local d = sqrt(dx * dx + dy * dy)
        while left <= d do
            out[#out + 1] = { X[i - 1] + dx * left / d, Y[i - 1] + dy * left / d }
            left = left + STEP
        end
        left, len = left - d, len + d
    end
    if left < STEP - 1 then out[#out + 1] = { X[#X], Y[#Y] } end
    q.dots, q.len = out, len
end

-- Where a place is on a way: find(x, y, hx, hy) = how far (nil past FIND),
-- the rank of its nearest place, one that goes the same way (hx, hy) first,
-- and whether that one does (> 0).
local function finder(dots, closed)
    local n, grid, hx, hy = #dots, {}, {}, {}
    for k, p in ipairs(dots) do
        local s = floor(p[1] / FIND + 5000) * 1e5 + floor(p[2] / FIND + 5000)
        grid[s] = grid[s] or {}
        table.insert(grid[s], k)
        local a = dots[closed and (k - 2) % n + 1 or max(1, k - 1)]
        local b = dots[closed and k % n + 1 or min(n, k + 1)]
        hx[k], hy[k] = b[1] - a[1], b[2] - a[2]
    end
    return function(x, y, dx, dy)
        local near, best, who, way = FIND, math.huge, nil, nil
        local cx, cy = floor(x / FIND + 5000), floor(y / FIND + 5000)
        for sx = cx - 1, cx + 1 do
            for sy = cy - 1, cy + 1 do
                for _, k in ipairs(grid[sx * 1e5 + sy] or {}) do
                    local d = sqrt((dots[k][1] - x) ^ 2 + (dots[k][2] - y) ^ 2)
                    if d <= FIND then
                        near = min(near, d)
                        local dot = dx and hx[k] * dx + hy[k] * dy or 1
                        local cost = d + (dot < 0 and 30 or 0)
                        if cost < best then best, who, way = cost, k, dot end
                    end
                end
            end
        end
        if who then return near, who, way end
    end, hx, hy
end

-- How much of a way is on another (0 to 1), and whether it goes the same way
-- there (> 0).
local function shared(q, find)
    local with, on, n = 0, 0, #q.dots
    for k, p in ipairs(q.dots) do
        local a, b = q.dots[max(1, k - 1)], q.dots[min(n, k + 1)]
        local d, _, way = find(p[1], p[2], b[1] - a[1], b[2] - a[2])
        if d then
            on = on + 1
            if d <= SIDE then with = with + (way > 0 and 1 or -1) end
        end
    end
    return on / n, with
end

-- One that goes against another, turned.
local function turn(q, find)
    local _, with = shared(q, find)
    if with >= 0 then return end
    q.back = true
    for _, t in ipairs({ q.dots, q.x, q.y }) do
        for i = 1, floor(#t / 2) do t[i], t[#t + 1 - i] = t[#t + 1 - i], t[i] end
    end
end

-- The one way that stands for laps that go round the same place: { { x, y },
-- ... }. Where most of them go by the same place, their middle; where they
-- part, the shortest of the ways taken there, never one nobody took. Each
-- counts for as many laps as it was made of.
local function blend(passes)
    local laps, len = {}, 0
    for i = max(1, #passes - MAX_LAPS + 1), #passes do
        laps[#laps + 1] = passes[i]
        len = len + passes[i].len
    end
    local n = max(24, min(300, floor(len / #laps / 7)))
    local all, W = {}, 0
    local x0, y0 = laps[1].x[1], laps[1].y[1]
    for _, q in ipairs(laps) do
        local lx, ly = q.x, q.y
        if (lx[1] - x0) ^ 2 + (ly[1] - y0) ^ 2 > GATE * GATE then
            -- it begins elsewhere: from its place nearest to where the first does
            local best, at, m = math.huge, 1, #q.dots
            for k, p in ipairs(q.dots) do
                local d = (p[1] - x0) ^ 2 + (p[2] - y0) ^ 2
                if d < best then best, at = d, k end
            end
            lx, ly = {}, {}
            for k = 0, m do
                local p = q.dots[(at + k - 1) % m + 1]
                lx[k + 1], ly[k + 1] = p[1], p[2]
            end
        end
        local e = even(lx, ly, n)
        e.w = min(q.n, MAX_LAPS)
        W = W + e.w
        all[#all + 1] = e
    end
    if #all == 1 then
        local out = {}
        for s = 1, n do out[s] = { all[1].x[s], all[1].y[s] } end
        straighten(out)
        return out
    end
    local band = floor(n * BAND)
    -- the place of a lap nearest to one of another, going the same way
    local function near(lap, from, s)
        local x, y, hx, hy = from.x[s], from.y[s], from.hx[s], from.hy[s]
        local best, at = math.huge, s
        for o = -band, band do
            local k = (s + o - 1) % n + 1
            local d = (lap.x[k] - x) ^ 2 + (lap.y[k] - y) ^ 2
            if d < best and lap.hx[k] * hx + lap.hy[k] * hy >= 0 then best, at = d, k end
        end
        return sqrt(best), at
    end
    -- the lap closest to all the others leads: it goes where they go, and they
    -- go where it does
    local ref, least = nil, math.huge
    for _, a in ipairs(all) do a.cost = a.len * 0.001 + a.gap end
    for _, a in ipairs(all) do
        for _, b in ipairs(all) do
            if a ~= b then
                local off = 0
                for s = 1, n, 5 do off = off + min(60, (near(b, a, s))) end
                a.cost, b.cost = a.cost + off * b.w, b.cost + off * a.w
            end
        end
    end
    for _, a in ipairs(all) do if a.cost < least then ref, least = a, a.cost end end
    local others, same = {}, {} -- same[s]: the middle there, when most agree
    for _, l in ipairs(all) do if l ~= ref then others[#others + 1] = { lap = l, d = {}, at = {} } end end
    local start
    for s = 1, n do
        local x, y = ref.x[s], ref.y[s]
        local sx, sy, w = x * ref.w, y * ref.w, ref.w
        for _, o in ipairs(others) do
            local d, at = near(o.lap, ref, s)
            o.d[s], o.at[s] = d, at
            if d <= AGREE then sx, sy, w = sx + o.lap.x[at] * o.lap.w, sy + o.lap.y[at] * o.lap.w, w + o.lap.w end
        end
        same[s] = w * 2 > W and { sx / w, sy / w } or false
        if same[s] and not start then start = s end
    end
    local out = {}
    if not start then
        for s = 1, n do out[s] = { ref.x[s], ref.y[s] } end
    else
        local s, done = start, 0
        while done < n do
            if same[s] then
                out[#out + 1] = same[s]
                s, done = s % n + 1, done + 1
            else
                local before, after, size = (s - 2) % n + 1, s, 0
                while not same[after] do after, size = after % n + 1, size + 1 end
                -- a lap's way from one place to another: its steps between, its length
                local function way(lap, a, b)
                    local steps, len = {}, 0
                    local x, y = same[before][1], same[before][2]
                    for k = 1, (b - a) % n - 1 do
                        local i = (a + k - 1) % n + 1
                        steps[#steps + 1] = { lap.x[i], lap.y[i] }
                        len = len + sqrt((lap.x[i] - x) ^ 2 + (lap.y[i] - y) ^ 2)
                        x, y = lap.x[i], lap.y[i]
                    end
                    return steps, len + sqrt((same[after][1] - x) ^ 2 + (same[after][2] - y) ^ 2)
                end
                local steps, len = way(ref, before, after)
                for _, o in ipairs(others) do
                    if o.d[before] <= AGREE and o.d[after] <= AGREE and (o.at[after] - o.at[before]) % n <= n / 2 then
                        local st, l = way(o.lap, o.at[before], o.at[after])
                        if l < len then steps, len = st, l end
                    end
                end
                for _, p in ipairs(steps) do out[#out + 1] = p end
                s, done = after, done + size
            end
        end
    end
    straighten(out)
    return soften(out)
end

-- What a way leaves another for: { { from, to (ranks on the other; nil: it
-- begins, or ends, elsewhere), steps, len }, ... }. left: things the other
-- misses; a step that reaches one counts, however near the other goes (off:
-- it really is elsewhere).
local function trips(q, find, left)
    local out, cur, last, n = {}, nil, nil, #q.dots
    local function leads(p)
        for _, th in ipairs(left or {}) do
            if (p[1] - th[1]) ^ 2 + (p[2] - th[2]) ^ 2 <= th.near * th.near then return true end
        end
        return false
    end
    for k, p in ipairs(q.dots) do
        local a, b = q.dots[max(1, k - 1)], q.dots[min(n, k + 1)]
        local d, who = find(p[1], p[2], b[1] - a[1], b[2] - a[2])
        if d and d <= SIDE and not leads(p) then
            if cur then cur.to, cur = who, nil end
            last = who
        else
            if not cur then
                cur = { from = last, steps = {} }
                out[#out + 1] = cur
            end
            cur.steps[#cur.steps + 1] = p
            cur.off = cur.off or not d or d > SIDE
        end
    end
    for _, t in ipairs(out) do t.len = (#t.steps + 1) * STEP end
    return out
end

local function lengthOf(list, closed)
    local n = 0
    for i = closed and 1 or 2, #list do
        local a, b = list[i > 1 and i - 1 or #list], list[i]
        n = n + sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2)
    end
    return n
end
local function reached(find, th)
    local d = find(th[1], th[2])
    return d ~= nil and d <= th.near
end
local function missed(find, things)
    local out = {}
    for _, th in ipairs(things) do if not reached(find, th) then out[#out + 1] = th end end
    return out
end
-- of those, how many a few steps reach
local function wins(steps, left)
    local n = 0
    for _, th in ipairs(left) do
        for _, p in ipairs(steps) do
            if (p[1] - th[1]) ^ 2 + (p[2] - th[2]) ^ 2 <= th.near * th.near then n = n + 1 break end
        end
    end
    return n
end

-- The way with one more detour of a lap or of a bit, when it leads to a thing
-- the way misses, unless that is too far for what it gives; or nil. What the
-- player chose (a place's [3]) is not left for another way, nor for some yards.
-- free: however far, but nothing is left out for it.
local function detour(loop, q, things, free)
    local find = finder(loop, true)
    local left = missed(find, things)
    if #left == 0 then return nil end
    local n, all = #loop, lengthOf(loop, true)
    local best, bestLeft, bestLen
    for _, t in ipairs(trips(q, find, left)) do
        local won = t.from and t.to and wins(t.steps, left) or 0
        if won > 0 and (t.off or not loop[t.from][3]) then
            local gap, chosen = (t.to - t.from) % n, false
            for i = 1, gap - 1 do chosen = chosen or loop[(t.from + i - 1) % n + 1][3] end
            local near = SHORT / all * n
            local function try(from) -- the way from there round to where he left it, then the detour
                local new = {}
                for i = 0, (t.from - from) % n do new[#new + 1] = loop[(from + i - 1) % n + 1] end
                for _, p in ipairs(t.steps) do new[#new + 1] = p end
                local len = lengthOf(new, true)
                if not free and len - all > (q.n and max(DETOUR, all * OF_LAP) or max(FED, all * OF_FED)) * won then return end
                local still = #missed(finder(new, true), things)
                if still < #left and (not free or still <= #left - won) and (not best or still < bestLeft or still == bestLeft and len < bestLen) then
                    best, bestLeft, bestLen = new, still, len
                end
            end
            if gap <= n / 2 and not chosen then try(t.to) end -- instead of what lies between
            if gap <= near or n - gap <= near then try(t.from % n + 1) end -- there and back
        end
    end
    return best
end

-- The way, and there and back along another one to what only that one leads to.
-- nil: nothing to go to.
local function spur(loop, q, things)
    local find, n = finder(loop, true), #loop
    local left = missed(find, things)
    for _, t in ipairs(#left > 0 and trips(q, find, left) or {}) do
        local steps, a, b = t.steps, nil, nil
        local function by(p) return select(2, find(p[1], p[2])) end -- it may begin, or end, beside the loop
        local from, to = t.from or by(steps[1]), t.to or by(steps[#steps])
        for k, p in ipairs(steps) do if wins({ p }, left) > 0 then a, b = a or k, k end end
        if a then
            local out, at, m = {}, nil, #steps
            local function up(i, j) for k = i, j do out[#out + 1] = steps[k] end end
            local function down(i, j) for k = i, j, -1 do out[#out + 1] = steps[k] end end
            local gap = from and to and (to - from) % n
            local there, back = from and 2 * b or math.huge, to and 2 * (m - a + 1) or math.huge
            local round = gap and m + min(gap, n - gap) or math.huge
            if not (from or to) then -- elsewhere: from the nearest place
                local best, s = math.huge, a
                for k, p in ipairs(loop) do
                    for i = a, b do
                        local d = (p[1] - steps[i][1]) ^ 2 + (p[2] - steps[i][2]) ^ 2
                        if d < best then best, at, s = d, k, i end
                    end
                end
                up(s, b) down(b - 1, a) up(a + 1, s)
            elseif round < there and round < back then -- on to where it comes back, then the way again from here
                if gap <= n / 2 then
                    at = from
                    up(1, m)
                    for i = gap, 1, -1 do out[#out + 1] = loop[(from + i - 1) % n + 1] end
                else
                    at = to
                    down(m, 1)
                    for i = n - gap, 1, -1 do out[#out + 1] = loop[(to + i - 1) % n + 1] end
                end
            elseif there <= back then
                at = from
                up(1, b) down(b - 1, 1)
            else
                at = to
                down(m, a) up(a + 1, m)
            end
            local new = {}
            for k = 1, at do new[k] = loop[k] end
            for _, p in ipairs(out) do new[#new + 1] = p end
            for k = at, n do new[#new + 1] = loop[k] end
            return new
        end
    end
end

-- One way of two: the loop goes wherever the other alone leads. ring: that one
-- is a loop too; away from the first, it is gone round whole, from the nearest
-- place.
local function gather(loop, q, things, ring)
    if ring then
        local find, dots, on = finder(loop, true), q.dots, nil
        for k, p in ipairs(dots) do
            local d = find(p[1], p[2])
            if not on and d and d <= SIDE then on = k end
        end
        if #things == 0 or not on then
            local best, at, s = math.huge, 1, 1
            for k, p in ipairs(loop) do
                for i, o in ipairs(dots) do
                    local d = (p[1] - o[1]) ^ 2 + (p[2] - o[2]) ^ 2
                    if d < best then best, at, s = d, k, i end
                end
            end
            local new = {}
            for k = 1, at do new[k] = loop[k] end
            for i = 0, #dots do new[#new + 1] = dots[(s + i - 1) % #dots + 1] end
            for k = at, #loop do new[#new + 1] = loop[k] end
            return new
        end
        local turned = {} -- it begins, and ends, on the first
        for i = 0, on and #dots or -1 do turned[#turned + 1] = dots[(on + i - 1) % #dots + 1] end
        q = { dots = turned }
    end
    for _, way in ipairs({ detour, spur }) do
        for _ = 1, 40 do
            local new = way(loop, q, things, true)
            if not new then break end
            loop = new
        end
    end
    return loop
end

-- The way through a part of a lap, or a bit, that the player chose: instead of
-- what lies between where it leaves it and where it comes back.
local function through(loop, q)
    dotsOf(q)
    local n, m = #loop, #q.dots
    if m < 2 then return loop end
    local find = finder(loop, true)
    turn(q, find)
    local function on(k) -- the loop's place there
        local a, b = q.dots[max(1, k - 1)], q.dots[min(m, k + 1)]
        local d, who, way = find(q.dots[k][1], q.dots[k][2], b[1] - a[1], b[2] - a[2])
        return d and way > 0 and who or nil
    end
    local i, j = 1, m
    while i < m and not on(i) do i = i + 1 end
    while j > i and not on(j) do j = j - 1 end
    if j - i < 1 then return loop end -- elsewhere
    local from, to = on(i), on(j)
    local gap = (to - from) % n
    if gap == 0 or gap > n / 2 and (j - i) < gap / 2 then to = from % n + 1 end -- there and back
    local new = {}
    for k = 0, (from - to) % n do new[#new + 1] = loop[(to + k - 1) % n + 1] end
    for k = i, j do new[#new + 1] = { q.dots[k][1], q.dots[k][2], true } end
    return new
end

-- What the laps and the bits of way make together. passes = { { x = {}, y =
-- {}, n (the laps it stands for; nil: a bit of way), time (of a lap), first
-- (the player chose it: the way is that lap's, not the middle of all) } };
-- chosen = the same, x and y only: parts he chose; things = { { x, y, near (yards: he opens it, or kills it, from there) } }.
-- nil without a lap, or { loop = { { x, y }, ... } (the first again at the
-- end), n, time (on average), others (the loops made elsewhere), aside (the
-- parts of the bits that are elsewhere) }. Each pass learns at: where on the
-- loop it begins (0 to 1), and back: it goes the other way round.
--
-- A bit counts where it follows the loop, as a lap does; where it leaves it
-- for something, the loop goes there too.
--
-- one: the route is made of two. All of it is one way then, however far: no
-- others, nothing aside.
function P.Merge(passes, things, chosen, one)
    local laps, bits = {}, {}
    for _, q in ipairs(passes) do
        q.back, q.at = nil, nil
        if #q.x > 1 then
            dotsOf(q)
            table.insert(q.n and laps or bits, q)
        end
    end
    if #laps == 0 then return nil end
    local groups = {}
    for _, q in ipairs(laps) do
        local home
        for _, g in ipairs(groups) do
            if not home and shared(q, g.find) >= 0.5 and shared(g[1], finder(q.dots, true)) >= 0.5 then home = g end
        end
        if home then
            turn(q, home.find)
        else
            home = { n = 0, time = 0, find = finder(q.dots, true) }
            groups[#groups + 1] = home
        end
        home[#home + 1] = q
        home.n, home.time = home.n + q.n, home.time + q.n * (q.time or 0)
        if q.first then
            home.first = home.first or {}
            table.insert(home.first, q)
        end
    end
    local main, out = groups[1], { others = {}, aside = {} }
    for _, g in ipairs(groups) do
        if g.first and not main.first or g.n > main.n and (g.first or not main.first) then main = g end
    end
    local function shut(list)
        list[#list + 1] = { list[1][1], list[1][2] }
        return list
    end
    for _, g in ipairs(groups) do if g ~= main and not one then table.insert(out.others, shut(blend(g))) end end
    out.n, out.time = main.n, main.time / main.n

    local loop = blend(main.first or main)
    local x0, y0 = loop[1][1], loop[1][2]
    local find, hx, hy = finder(loop, true)
    local sum, fed = {}, false
    for i = max(1, #bits - MAX_LAPS + 1), main.first and 0 or #bits do
        local q = bits[i]
        turn(q, find)
        local on = finder(q.dots)
        for k, p in ipairs(loop) do
            local d, who, way = on(p[1], p[2], hx[k], hy[k])
            if d and way > 0 and (q.dots[who][1] - p[1]) ^ 2 + (q.dots[who][2] - p[2]) ^ 2 <= AGREE * AGREE then
                local s = sum[k] or { 0, 0, 0 }
                sum[k], fed = s, true
                s[1], s[2], s[3] = s[1] + q.dots[who][1], s[2] + q.dots[who][2], s[3] + 1
            end
        end
    end
    if fed then
        local w = min(main.n, MAX_LAPS)
        for k, s in pairs(sum) do
            loop[k] = { (loop[k][1] * w + s[1]) / (w + s[3]), (loop[k][2] * w + s[2]) / (w + s[3]) }
        end
        loop = soften(loop)
    end
    for _, p in ipairs(main.first and loop or {}) do p[3] = true end
    for _, q in ipairs(chosen or {}) do if #q.x > 1 then loop = through(loop, q) end end
    for _, list in ipairs({ main, bits }) do
        for _, q in ipairs(list) do
            for _ = 1, 20 do
                local new = detour(loop, q, things)
                if not new then break end
                loop = new
            end
        end
    end
    if one then
        local before = lengthOf(loop, true)
        for _, g in ipairs(groups) do
            if g ~= main then
                loop = gather(loop, { dots = blend(g) }, things, true)
                out.n = out.n + g.n
            end
        end
        for _, list in ipairs({ laps, bits }) do
            for _, q in ipairs(list) do loop = gather(loop, q, things) end
        end
        out.time = out.time * lengthOf(loop, true) / max(before, 1)
    end
    -- it begins where it did
    local best, first = math.huge, 1
    for k, p in ipairs(loop) do
        local d = (p[1] - x0) ^ 2 + (p[2] - y0) ^ 2
        if d < best then best, first = d, k end
    end
    local n, turned = #loop, {}
    for k = 1, n do turned[k] = loop[(first + k - 2) % n + 1] end
    loop, find = turned, finder(turned, true)

    for _, q in ipairs(main) do
        local a, b = q.dots[1], q.dots[2]
        local _, who = find(a[1], a[2], b[1] - a[1], b[2] - a[2])
        q.at = who and (who - 1) / n or nil
    end
    local left = missed(find, things)
    for _, q in ipairs(one and {} or bits) do
        for _, t in ipairs(trips(q, find)) do
            if (t.from and t.to) and wins(t.steps, left) > 0 or not (t.from and t.to) and t.len >= ASIDE then
                local leg = { t.from and loop[t.from] or nil }
                for _, p in ipairs(t.steps) do leg[#leg + 1] = p end
                if t.to then leg[#leg + 1] = loop[t.to] end
                if #leg > 1 then table.insert(out.aside, leg) end
            end
        end
    end
    out.loop = shut(loop)
    return out
end

-- Points in the order the way meets them. at(p): x, y, and where in the lap
-- it was met (0 to 1) when known, for a corridor taken twice.
function P.Order(loop, points, at)
    local len = { 0 }
    for i = 2, #loop do len[i] = len[i - 1] + sqrt((loop[i][1] - loop[i - 1][1]) ^ 2 + (loop[i][2] - loop[i - 1][2]) ^ 2) end
    local all = max(len[#loop], 1)
    local rank, place, out = {}, {}, {}
    for i, p in ipairs(points) do
        local x, y, met = at(p)
        local best = math.huge
        for k = 1, #loop - 1 do
            local ax, ay = loop[k][1], loop[k][2]
            local dx, dy = loop[k + 1][1] - ax, loop[k + 1][2] - ay
            local d2 = dx * dx + dy * dy
            local f = d2 > 0 and max(0, min(1, ((x - ax) * dx + (y - ay) * dy) / d2)) or 0
            local d = sqrt((x - ax - f * dx) ^ 2 + (y - ay - f * dy) ^ 2)
            local here = (len[k] + f * (len[k + 1] - len[k])) / all
            if met then
                local off = math.abs(here - met)
                if min(off, 1 - off) > 0.25 then d = d + 40 end
            end
            if d < best then best, place[p] = d, here end
        end
        rank[p], out[i] = i, p
    end
    table.sort(out, function(a, b)
        if place[a] ~= place[b] then return place[a] < place[b] end
        return rank[a] < rank[b]
    end)
    return out
end
