local Blitbuffer    = require("ffi/blitbuffer")
local Geom          = require("ui/geometry")
local RenderText    = require("ui/rendertext")

local _dir = debug.getinfo(1, "S").source:sub(2):match("(.*[/\\])") or "./"
local function lrequire_common(name)
    local key = _dir .. "common/" .. name
    if not package.loaded[key] then
        package.loaded[key] = assert(loadfile(_dir .. "common/" .. name .. ".lua"))()
    end
    return package.loaded[key]
end

local common           = lrequire_common("base_board_widget")
local BaseBoardWidget  = common.BaseBoardWidget
local drawLine         = common.drawLine
local drawDiagonalLine = common.drawDiagonalLine
local drawConflictMark = common.drawConflictMark

local Size = require("ui/size")

local DISPLAY_PINS_ON_GIVEN = true

local function digitToChar(d)
    return d <= 9 and tostring(d) or string.char(55 + d)
end

local JigsawBoardWidget = BaseBoardWidget:extend{
    board = nil,
}

-- The board tells sudoku-common its boxes are 1×9 (the rows again, see
-- board.lua), but notes still go in a 3×3 grid inside each cell: size the
-- note font as for 3×3 boxes.
function JigsawBoardWidget:init()
    local b = self.board
    local br, bc = b.box_rows, b.box_cols
    b.box_rows, b.box_cols = 3, 3
    BaseBoardWidget.init(self)
    b.box_rows, b.box_cols = br, bc
end

function JigsawBoardWidget:paintTo(bb, x, y)
    if not self.board then return end
    local n        = self.n
    local box_rows = self.box_rows
    local box_cols = self.box_cols
    self.paint_rect = Geom:new{ x = x, y = y, w = self.dimen.w, h = self.dimen.h }
    local cell = self.dimen.w / n

    bb:paintRect(x, y, self.dimen.w, self.dimen.h, Blitbuffer.COLOR_WHITE)

    local sel_row, sel_col = self.board:getSelection()
    local band_highlight = Blitbuffer.COLOR_GRAY_D
    local cell_highlight = Blitbuffer.COLOR_GRAY
    bb:paintRect(x + (sel_col - 1) * cell, y, cell, self.dimen.h, band_highlight)
    bb:paintRect(x, y + (sel_row - 1) * cell, self.dimen.w, cell, band_highlight)
    bb:paintRect(x + (sel_col - 1) * cell, y + (sel_row - 1) * cell, cell, cell, cell_highlight)

    -- Thin lines between all cells, then thick ones wherever two cells
    -- belong to different regions, and round the board.
    local black = Blitbuffer.COLOR_BLACK
    local thin  = Size.line.thin
    local thick = math.max(Size.line.thick, math.floor(cell / 14))
    for i = 0, n do
        drawLine(bb, x + math.floor(i * cell), y, thin, self.dimen.h, black)
        drawLine(bb, x, y + math.floor(i * cell), self.dimen.w, thin, black)
    end
    local ids = self.board:getRegionIds()
    local half = math.floor(thick / 2)
    local seg = math.ceil(cell) + thick
    for r = 1, n do
        for c = 1, n do
            local x0 = x + math.floor((c - 1) * cell)
            local y0 = y + math.floor((r - 1) * cell)
            -- Segments overlap their neighbours by half a line so corners
            -- join, clipped to the board.
            if c < n and ids[r][c] ~= ids[r][c + 1] then
                local sy = math.max(y, y0 - half)
                local ey = math.min(y + self.dimen.h, y0 - half + seg)
                drawLine(bb, x + math.floor(c * cell) - half, sy, thick, ey - sy, black)
            end
            if r < n and ids[r][c] ~= ids[r + 1][c] then
                local sx = math.max(x, x0 - half)
                local ex = math.min(x + self.dimen.w, x0 - half + seg)
                drawLine(bb, sx, y + math.floor(r * cell) - half, ex - sx, thick, black)
            end
        end
    end
    drawLine(bb, x, y, self.dimen.w, thick, black)
    drawLine(bb, x, y + self.dimen.h - thick, self.dimen.w, thick, black)
    drawLine(bb, x, y, thick, self.dimen.h, black)
    drawLine(bb, x + self.dimen.w - thick, y, thick, self.dimen.h, black)

    for row = 1, n do
        for col = 1, n do
            local value, is_given = self.board:getDisplayValue(row, col)
            if value then
                local cell_x = x + (col - 1) * cell
                local cell_y = y + (row - 1) * cell
                local color
                if self.board:isShowingSolution() and not is_given then
                    color = Blitbuffer.COLOR_GRAY_4
                elseif is_given then
                    color = Blitbuffer.COLOR_BLACK
                else
                    color = Blitbuffer.COLOR_GRAY_2
                end
                local is_conflict = self.board:isConflict(row, col)
                if is_conflict then
                    color = Blitbuffer.COLOR_BLACK
                end
                local text        = digitToChar(value)
                local cell_padding = self.number_cell_padding or 0
                local cell_inner  = math.max(1, math.floor(cell - 2 * cell_padding))
                local metrics     = RenderText:sizeUtf8Text(0, cell_inner, self.number_face, text, true, false)
                local text_w      = metrics.x
                local baseline    = cell_y + cell_padding + math.floor((cell_inner + metrics.y_top - metrics.y_bottom) / 2)
                local text_x      = cell_x + cell_padding + math.floor((cell_inner - text_w) / 2)
                RenderText:renderUtf8Text(bb, text_x, baseline, self.number_face, text, true, is_conflict, color)
                if is_conflict then
                    drawConflictMark(bb, cell_x, cell_y, cell)
                end
                if is_given and DISPLAY_PINS_ON_GIVEN then
                    local dot     = math.max(1, math.floor(cell / 18))
                    local padding = math.max(1, math.floor(cell / 20))
                    local dot_color = Blitbuffer.COLOR_GRAY_4
                    bb:paintRect(cell_x + padding,              cell_y + padding,              dot, dot, dot_color)
                    bb:paintRect(cell_x + cell - padding - dot, cell_y + padding,              dot, dot, dot_color)
                    bb:paintRect(cell_x + padding,              cell_y + cell - padding - dot, dot, dot, dot_color)
                    bb:paintRect(cell_x + cell - padding - dot, cell_y + cell - padding - dot, dot, dot, dot_color)
                elseif self.board:hasWrongMark(row, col) then
                    local padding   = math.max(1, math.floor(cell / 12))
                    local diag_len  = math.max(0, math.floor(cell - padding * 2))
                    local thickness = math.max(2, math.floor(cell / 18))
                    drawDiagonalLine(bb, cell_x + padding, cell_y + padding,        diag_len, 1,  1, Blitbuffer.COLOR_BLACK, thickness)
                    drawDiagonalLine(bb, cell_x + padding, cell_y + cell - padding, diag_len, 1, -1, Blitbuffer.COLOR_BLACK, thickness)
                end
            else
                local notes = self.board:getCellNotes(row, col)
                if notes then
                    local mini_w       = cell / box_cols
                    local mini_h       = cell / box_rows
                    local mini_padding = self.note_mini_padding or 0
                    local mini_inner_w = math.max(1, math.floor(mini_w - 2 * mini_padding))
                    local mini_inner_h = math.max(1, math.floor(mini_h - 2 * mini_padding))
                    for digit = 1, n do
                        if notes[digit] then
                            local mini_col    = (digit - 1) % box_cols
                            local mini_row    = math.floor((digit - 1) / box_cols)
                            local mini_x      = x + (col - 1) * cell + mini_col * mini_w
                            local mini_y      = y + (row - 1) * cell + mini_row * mini_h
                            local note_text   = digitToChar(digit)
                            local note_m      = RenderText:sizeUtf8Text(0, mini_inner_w, self.note_face, note_text, true, false)
                            local note_baseline = mini_y + mini_padding + math.floor((mini_inner_h + note_m.y_top - note_m.y_bottom) / 2)
                            local note_x      = mini_x + mini_padding + math.floor((mini_inner_w - note_m.x) / 2)
                            RenderText:renderUtf8Text(bb, note_x, note_baseline, self.note_face, note_text, true, false, Blitbuffer.COLOR_GRAY_4)
                        end
                    end
                end
            end
        end
    end
end

return JigsawBoardWidget
