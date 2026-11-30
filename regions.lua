-- regions.lua — the irregular regions of a 9×9 board.
--
-- A layout is a string of 81 digits '1'..'9', row by row: the region of
-- each cell. Every region has 9 connected cells (orthogonally).
--
-- Layouts are drawn offline (tools/build_layouts.lua) by trading cells
-- between neighbouring regions of the classic 3×3 boxes, and only those
-- that the solved-grid search fills quickly are kept in layouts.lua: some
-- layouts have no solved grid at all, and searching one to the end would
-- hang the game. At play time a stored layout is picked and turned or
-- mirrored (8 ways), which keeps it valid.
--
-- Pure Lua, no KOReader dependency.

local N = 9

local Regions = { N = N }

-- Region id grid ids[r][c] from a layout string.
function Regions.decode(s)
    local ids = {}
    for r = 1, N do
        ids[r] = {}
        for c = 1, N do
            local k = (r - 1) * N + c
            ids[r][c] = string.byte(s, k) - 48
        end
    end
    return ids
end

function Regions.encode(ids)
    local out = {}
    for r = 1, N do
        for c = 1, N do out[#out + 1] = string.char(48 + ids[r][c]) end
    end
    return table.concat(out)
end

-- The classic boxes as a layout.
function Regions.boxes()
    local ids = {}
    for r = 1, N do
        ids[r] = {}
        for c = 1, N do
            ids[r][c] = math.floor((r - 1) / 3) * 3 + math.floor((c - 1) / 3) + 1
        end
    end
    return ids
end

-- One of the 8 symmetries of the square (k = 1..8), applied to a layout.
-- Region ids are then renumbered in reading order, so equal layouts give
-- equal strings.
function Regions.transform(ids, k)
    local out = {}
    for r = 1, N do out[r] = {} end
    for r = 1, N do
        for c = 1, N do
            local rr, cc = r, c
            local t = (k - 1) % 4
            for _ = 1, t do rr, cc = cc, N + 1 - rr end     -- quarter turn
            if k > 4 then cc = N + 1 - cc end                -- mirror
            out[rr][cc] = ids[r][c]
        end
    end
    return Regions.renumber(out)
end

function Regions.renumber(ids)
    local map, next_id, out = {}, 0, {}
    for r = 1, N do
        out[r] = {}
        for c = 1, N do
            local v = ids[r][c]
            if not map[v] then next_id = next_id + 1; map[v] = next_id end
            out[r][c] = map[v]
        end
    end
    return out
end

local DIRS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }

-- Is region `id` one connected piece?
local function connected(ids, id)
    local start
    local size = 0
    for r = 1, N do
        for c = 1, N do
            if ids[r][c] == id then
                size = size + 1
                start = start or { r, c }
            end
        end
    end
    if not start then return false end
    local seen = { [start[1] * 16 + start[2]] = true }
    local stack, reached = { start }, 1
    while #stack > 0 do
        local p = table.remove(stack)
        for _, d in ipairs(DIRS) do
            local r, c = p[1] + d[1], p[2] + d[2]
            if r >= 1 and r <= N and c >= 1 and c <= N and ids[r][c] == id and not seen[r * 16 + c] then
                seen[r * 16 + c] = true
                reached = reached + 1
                stack[#stack + 1] = { r, c }
            end
        end
    end
    return reached == size
end
Regions.connected = connected

-- Every region has N cells and is connected.
function Regions.valid(ids)
    local count = {}
    for r = 1, N do
        for c = 1, N do
            local v = ids[r][c]
            if type(v) ~= "number" or v < 1 or v > N then return false end
            count[v] = (count[v] or 0) + 1
        end
    end
    for id = 1, N do
        if count[id] ~= N or not connected(ids, id) then return false end
    end
    return true
end

-- A random layout: `swaps` trades of one cell each way between two
-- neighbouring regions, each kept only when both regions stay connected.
-- randInt(n) returns 1..n. Bounded by tries, never by the clock.
function Regions.random(randInt, swaps)
    local ids = Regions.boxes()
    local done, tries = 0, 0
    while done < swaps and tries < swaps * 60 do
        tries = tries + 1
        local r, c = randInt(N), randInt(N)
        local d = DIRS[randInt(4)]
        local r2, c2 = r + d[1], c + d[2]
        if r2 >= 1 and r2 <= N and c2 >= 1 and c2 <= N and ids[r][c] ~= ids[r2][c2] then
            local A, B = ids[r][c], ids[r2][c2]
            -- A cell of B, other than (r2, c2), touching A elsewhere: it goes
            -- to A while (r, c) goes to B, so both keep N cells.
            local cands = {}
            for rr = 1, N do
                for cc = 1, N do
                    if ids[rr][cc] == B and not (rr == r2 and cc == c2) then
                        for _, e in ipairs(DIRS) do
                            local a1, a2 = rr + e[1], cc + e[2]
                            if a1 >= 1 and a1 <= N and a2 >= 1 and a2 <= N
                                    and ids[a1][a2] == A and not (a1 == r and a2 == c) then
                                cands[#cands + 1] = { rr, cc }
                                break
                            end
                        end
                    end
                end
            end
            if #cands > 0 then
                local b = cands[randInt(#cands)]
                ids[r][c], ids[b[1]][b[2]] = B, A
                if connected(ids, A) and connected(ids, B) then
                    done = done + 1
                else
                    ids[r][c], ids[b[1]][b[2]] = A, B
                end
            end
        end
    end
    return Regions.renumber(ids)
end

-- The regions as puzzle_generator wants them: a list of cell lists.
function Regions.cellLists(ids)
    local lists = {}
    for id = 1, N do lists[id] = {} end
    for r = 1, N do
        for c = 1, N do
            local l = lists[ids[r][c]]
            l[#l + 1] = { r = r, c = c }
        end
    end
    return lists
end

-- How far a layout is from the classic boxes: cells not in their box's
-- region (after matching each region to the box it overlaps most).
function Regions.distanceFromBoxes(ids)
    local boxes = Regions.boxes()
    local overlap = {}
    for r = 1, N do
        for c = 1, N do
            local k = ids[r][c] * 16 + boxes[r][c]
            overlap[k] = (overlap[k] or 0) + 1
        end
    end
    local same = 0
    for id = 1, N do
        local best = 0
        for b = 1, N do best = math.max(best, overlap[id * 16 + b] or 0) end
        same = same + best
    end
    return N * N - same
end

return Regions
