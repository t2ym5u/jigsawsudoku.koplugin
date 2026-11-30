local DIR = debug.getinfo(1, "S").source:sub(2):match("(.*[/\\])") or "./"

package.preload["gettext"] = function()
    return setmetatable({}, { __call = function(_, s) return s end })
end
package.path = DIR .. "common/?.lua;" .. DIR .. "?.lua;" .. package.path

describe("Irregular sudoku", function()
    local Mod, JigsawBoard, Regions, bank

    setup(function()
        Mod = assert(loadfile(DIR .. "board.lua"))()
        JigsawBoard = Mod.JigsawBoard
        Regions = assert(loadfile(DIR .. "regions.lua"))()
        bank = assert(loadfile(DIR .. "layouts.lua"))()
    end)

    describe("layouts", function()
        it("the bank holds valid, distinct layouts far from the 3x3 boxes", function()
            assert.is_true(#bank >= 100)
            local seen = {}
            for _, s in ipairs(bank) do
                assert.are.equal(81, #s)
                local ids = Regions.decode(s)
                assert.is_true(Regions.valid(ids), s)
                assert.is_true(Regions.distanceFromBoxes(ids) >= 20, s)
                assert.is_nil(seen[s])
                seen[s] = true
            end
        end)

        it("turning or mirroring keeps a layout valid, and 4 quarter turns give it back", function()
            local ids = Regions.decode(bank[1])
            for k = 1, 8 do
                assert.is_true(Regions.valid(Regions.transform(ids, k)))
            end
            local t = ids
            for _ = 1, 4 do t = Regions.transform(t, 2) end
            assert.are.equal(Regions.encode(Regions.renumber(ids)), Regions.encode(t))
            assert.are.equal(Regions.encode(Regions.renumber(ids)), Regions.encode(Regions.transform(ids, 1)))
        end)

        it("rejects a region split in two or of the wrong size", function()
            local ids = Regions.boxes()
            assert.is_true(Regions.valid(ids))
            ids[1][1], ids[5][5] = ids[5][5], ids[1][1]
            assert.is_false(Regions.valid(ids))
        end)
    end)

    describe("generate", function()
        it("deals a solution valid on rows, columns and every region", function()
            for seed = 1, 3 do
                math.randomseed(seed)
                local b = JigsawBoard:new()
                b:generate("medium", math.random)
                assert.is_true(Regions.valid(b:getRegionIds()))
                local function check(cells)
                    local seen = {}
                    for _, p in ipairs(cells) do
                        local d = b.solution[p.r][p.c]
                        assert.is_nil(seen[d])
                        seen[d] = true
                    end
                end
                for i = 1, 9 do
                    local row, col = {}, {}
                    for j = 1, 9 do row[j] = { r = i, c = j }; col[j] = { r = j, c = i } end
                    check(row); check(col)
                end
                for _, region in ipairs(b:getExtraRegions()) do
                    assert.are.equal(9, #region)
                    check(region)
                end
                for r = 1, 9 do
                    for c = 1, 9 do
                        local g = b.puzzle[r][c]
                        assert.is_true(g == 0 or g == b.solution[r][c])
                    end
                end
            end
        end)

        it("different seeds give different layouts", function()
            local layouts = {}
            for seed = 1, 6 do
                math.randomseed(seed)
                local b = JigsawBoard:new()
                b:generate("easy", math.random)
                layouts[b.layout] = true
            end
            local k = 0
            for _ in pairs(layouts) do k = k + 1 end
            assert.is_true(k >= 5)
        end)
    end)

    describe("conflicts", function()
        it("flags a duplicate inside an irregular region, not across regions", function()
            math.randomseed(4)
            local b = JigsawBoard:new()
            b:generate("easy", math.random)
            for r = 1, 9 do for c = 1, 9 do b.puzzle[r][c] = 0; b.user[r][c] = 0 end end
            local region = b:getExtraRegions()[1]
            -- Two cells of region 1 in different rows and columns.
            local a, z
            for i = 1, #region do
                for j = i + 1, #region do
                    if region[i].r ~= region[j].r and region[i].c ~= region[j].c then a, z = region[i], region[j] end
                end
            end
            b.user[a.r][a.c], b.user[z.r][z.c] = 5, 5
            b:recalcConflicts()
            assert.is_true(b:isConflict(a.r, a.c))
            assert.is_true(b:isConflict(z.r, z.c))
        end)
    end)

    describe("serialize / load", function()
        it("round-trips the layout and the grids", function()
            math.randomseed(2)
            local b = JigsawBoard:new()
            b:generate("hard", math.random)
            local b2 = JigsawBoard:new()
            assert.is_true(b2:load(b:serialize()))
            assert.are.equal(b.layout, b2.layout)
            assert.are.same(b.puzzle, b2.puzzle)
            assert.are.same(b.solution, b2.solution)
            assert.are.equal(1, b2.box_rows)
        end)

        it("refuses a save without a valid layout", function()
            math.randomseed(2)
            local b = JigsawBoard:new()
            b:generate("easy", math.random)
            local data = b:serialize()
            data.layout = nil
            assert.is_false(JigsawBoard:new():load(data))
            data.layout = string.rep("1", 81)
            assert.is_false(JigsawBoard:new():load(data))
        end)
    end)
end)
