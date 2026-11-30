local _dir = debug.getinfo(1, "S").source:sub(2):match("(.*[/\\])") or "./"
local function lrequire_common(name)
    local key = _dir .. "common/" .. name
    if not package.loaded[key] then
        package.loaded[key] = assert(loadfile(_dir .. "common/" .. name .. ".lua"))()
    end
    return package.loaded[key]
end

local grid_utils       = lrequire_common("sudoku_grid_utils")
local puzzle_generator = lrequire_common("puzzle_generator")
local BaseBoard        = lrequire_common("base_board")

local emptyGrid        = grid_utils.emptyGrid
local emptyNotes       = grid_utils.emptyNotes
local emptyMarkerGrid  = grid_utils.emptyMarkerGrid
local copyGrid         = grid_utils.copyGrid
local copyNotes        = grid_utils.copyNotes

local tryFillBoard = puzzle_generator.tryFillBoard
local createPuzzle = puzzle_generator.createPuzzle

local function lrequire(name)
    local key = _dir .. name
    if not package.loaded[key] then
        package.loaded[key] = assert(loadfile(_dir .. name .. ".lua"))()
    end
    return package.loaded[key]
end
local Regions = lrequire("regions")

local DEFAULT_DIFFICULTY = "medium"

-- Irregular sudoku: rows, columns and nine irregular regions of nine cells.
-- sudoku-common knows boxes and extra regions: here the "boxes" are 1×9,
-- i.e. the rows again (a constraint that adds nothing), and the irregular
-- regions are the extra regions. The layout comes from layouts.lua (see
-- regions.lua for why it is a checked bank), turned or mirrored at random.
local BOX_ROWS, BOX_COLS = 1, 9
local FILL_RESTARTS = 20

local JigsawBoard = setmetatable({}, { __index = BaseBoard })
JigsawBoard.__index = JigsawBoard

function JigsawBoard:new()
    local n = 9
    local board = {
        n               = n,
        box_rows        = BOX_ROWS,
        box_cols        = BOX_COLS,
        grid_id         = "9x9",
        layout          = Regions.encode(Regions.boxes()),
        puzzle          = emptyGrid(n),
        solution        = emptyGrid(n),
        user            = emptyGrid(n),
        conflicts       = emptyGrid(n),
        notes           = emptyNotes(n),
        wrong_marks     = emptyMarkerGrid(n),
        selected        = { row = 1, col = 1 },
        difficulty      = DEFAULT_DIFFICULTY,
        reveal_solution = false,
        undo_stack      = {},
    }
    setmetatable(board, self)
    board:_setLayout(board.layout)
    board:recalcConflicts()
    return board
end

-- Region ids per cell (region_ids[r][c] = 1..9) and the cell lists.
function JigsawBoard:_setLayout(layout)
    self.layout       = layout
    self.region_ids   = Regions.decode(layout)
    self.region_lists = Regions.cellLists(self.region_ids)
end

function JigsawBoard:getRegionIds()
    return self.region_ids
end

function JigsawBoard:recalcConflicts()
    BaseBoard.recalcConflicts(self)
    local function markConflicts(cells)
        local map = {}
        for _, cell in ipairs(cells) do
            if cell.value ~= 0 then
                map[cell.value] = map[cell.value] or {}
                table.insert(map[cell.value], cell)
            end
        end
        for _, positions in pairs(map) do
            if #positions > 1 then
                for _, pos in ipairs(positions) do
                    self.conflicts[pos.row][pos.col] = true
                end
            end
        end
    end
    for _, region in ipairs(self.region_lists) do
        local cells = {}
        for _, cell in ipairs(region) do
            cells[#cells + 1] = { row = cell.r, col = cell.c, value = self:getWorkingValue(cell.r, cell.c) }
        end
        markConflicts(cells)
    end
end

function JigsawBoard:serialize()
    local n = self.n
    return {
        n               = n,
        layout          = self.layout,
        box_rows        = self.box_rows,
        box_cols        = self.box_cols,
        grid_id         = self.grid_id,
        puzzle          = copyGrid(self.puzzle, n),
        solution        = copyGrid(self.solution, n),
        user            = copyGrid(self.user, n),
        notes           = copyNotes(self.notes, n),
        wrong_marks     = copyGrid(self.wrong_marks, n),
        selected        = { row = self.selected.row, col = self.selected.col },
        difficulty      = self.difficulty,
        reveal_solution = self.reveal_solution,
    }
end

function JigsawBoard:load(state)
    if not state or not state.puzzle or not state.solution or not state.user then
        return false
    end
    if type(state.layout) ~= "string" or #state.layout ~= 81
            or not Regions.valid(Regions.decode(state.layout)) then
        return false
    end
    self.n        = 9
    self.box_rows = BOX_ROWS
    self.box_cols = BOX_COLS
    self.grid_id  = "9x9"
    self:_setLayout(state.layout)
    local n = self.n
    self.puzzle      = copyGrid(state.puzzle, n)
    self.solution    = copyGrid(state.solution, n)
    self.user        = copyGrid(state.user, n)
    self.notes       = copyNotes(state.notes, n)
    self.wrong_marks = state.wrong_marks and copyGrid(state.wrong_marks, n) or emptyMarkerGrid(n)
    self.conflicts   = emptyGrid(n)
    self.difficulty  = state.difficulty or DEFAULT_DIFFICULTY
    self.undo_stack  = {}
    if state.selected then
        self.selected = {
            row = math.max(1, math.min(n, state.selected.row or 1)),
            col = math.max(1, math.min(n, state.selected.col or 1)),
        }
    else
        self.selected = { row = 1, col = 1 }
    end
    self.reveal_solution = state.reveal_solution or false
    self:recalcConflicts()
    return true
end

-- Hints must reason with the same constraints the generator used, otherwise
-- they would miss every deduction that depends on this variant's extra units
-- (and could even point at a cell the classic rules leave ambiguous).
function JigsawBoard:getExtraRegions()
    return self.region_lists
end

-- A layout from the bank, turned or mirrored, and a solved grid for it.
-- Every bank layout was filled within 2 tries on 6 seeds when the bank was
-- built; should one still fail here, the next layout is tried (counted,
-- never timed, so a seed gives the same game everywhere).
local function drawLayout(randInt)
    local bank = lrequire("layouts")
    local first = randInt(#bank)
    local turn  = randInt(8)
    for k = 0, #bank - 1 do
        local s = bank[(first - 1 + k) % #bank + 1]
        local ids = Regions.transform(Regions.decode(s), turn)
        local lists = Regions.cellLists(ids)
        local solution = tryFillBoard(9, BOX_ROWS, BOX_COLS, lists, randInt, FILL_RESTARTS)
        if solution then return Regions.encode(ids), lists, solution end
    end
    error("jigsawsudoku: no layout of the bank could be filled")
end

function JigsawBoard:generate(difficulty, randInt, on_progress)
    randInt = randInt or math.random
    self.difficulty = difficulty or self.difficulty or DEFAULT_DIFFICULTY
    local n, box_rows, box_cols = self.n, self.box_rows, self.box_cols
    local layout, regions, solution = drawLayout(randInt)
    self:_setLayout(layout)
    local puzzle   = createPuzzle(solution, self.difficulty, n, box_rows, box_cols, regions, randInt, on_progress)
    self.puzzle          = puzzle
    self.solution        = solution
    self.user            = emptyGrid(n)
    self.notes           = emptyNotes(n)
    self.wrong_marks     = emptyMarkerGrid(n)
    self.selected        = { row = 1, col = 1 }
    self.reveal_solution = false
    self.undo_stack      = {}
    self:recalcConflicts()
end

function JigsawBoard:isGiven(row, col)
    return self.puzzle[row][col] ~= 0
end

function JigsawBoard:getWorkingValue(row, col)
    local given = self.puzzle[row][col]
    if given ~= 0 then return given end
    return self.user[row][col]
end

function JigsawBoard:getDisplayValue(row, col)
    if self.reveal_solution then
        return self.solution[row][col], self:isGiven(row, col)
    end
    if self:isGiven(row, col) then
        return self.puzzle[row][col], true
    end
    local value = self.user[row][col]
    if value == 0 then return nil end
    return value, false
end

function JigsawBoard:clearUndoHistory()
    self.undo_stack = {}
end

function JigsawBoard:isConflict(row, col)
    return self.conflicts[row][col]
end

return {
    JigsawBoard        = JigsawBoard,
    DEFAULT_DIFFICULTY = DEFAULT_DIFFICULTY,
}
