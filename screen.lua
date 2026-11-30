local _dir = debug.getinfo(1, "S").source:sub(2):match("(.*[/\\])") or "./"
local function lrequire(name)
    local key = _dir .. name
    if not package.loaded[key] then
        package.loaded[key] = assert(loadfile(_dir .. name .. ".lua"))()
    end
    return package.loaded[key]
end
local function lrequire_common(name)
    local key = _dir .. "common/" .. name
    if not package.loaded[key] then
        package.loaded[key] = assert(loadfile(_dir .. "common/" .. name .. ".lua"))()
    end
    return package.loaded[key]
end

local Device          = require("device")
local Menu            = require("ui/widget/menu")
local UIManager       = require("ui/uimanager")
local _               = require("i18n")
local T               = require("ffi/util").template

local JigsawBoardWidget = lrequire("board_widget")

local common          = lrequire_common("base_screen")
local BaseScreen      = common.BaseScreen
local DIFFICULTY_ORDER  = common.DIFFICULTY_ORDER
local DIFFICULTY_LABELS = common.DIFFICULTY_LABELS
local generateWithProgress = common.generateWithProgress

local DeviceScreen = Device.screen

local GAME_RULES_EN = _([[
Irregular Sudoku — Rules

Fill the 9×9 grid with the digits 1 to 9:
• each row and each column contains every digit exactly once;
• each of the nine regions outlined in bold contains every digit exactly once.

The regions are not 3×3 boxes: each has nine cells of its own shape, and the shapes change from one game to the next.

Every puzzle has a single solution, found by reasoning alone.]])

local GAME_RULES_FR = [[
Sudoku irrégulier — Règles

Remplissez la grille 9×9 avec les chiffres 1 à 9 :
• chaque ligne et chaque colonne contient chaque chiffre exactement une fois ;
• chacune des neuf régions entourées d'un trait épais contient chaque chiffre exactement une fois.

Les régions ne sont pas des carrés 3×3 : chacune a neuf cases et sa propre forme, et les formes changent d'une partie à l'autre.

Chaque grille a une seule solution, trouvée par le raisonnement seul.
]]

local JigsawScreen = BaseScreen:extend{}

function JigsawScreen:buildLayout()
    local title_bar = self:buildTitleBar(_("Irregular Sudoku"), function()
        return {
            { text = _("New game"),                  callback = function() self:onNewGame() end },
            { text = self:getDifficultyButtonText(), callback = function() self:openDifficultyMenu() end },
            { text = self.board:isShowingSolution() and _("Hide solution") or _("Show solution"),
              callback = function() self:toggleSolution() end },
            self:makeRulesButtonConfig(GAME_RULES_EN, GAME_RULES_FR),
        }
    end)
    local controls = self:buildKeypadControls()
    self.board_widget = JigsawBoardWidget:new{
        board              = self.board,
        max_size           = self:getBoardMaxSize(title_bar, controls),
        onSelectionChanged = function() self:updateStatus() end,
    }
    self:placeBoard(title_bar, self.board_widget, controls)
    self:ensureShowButtonState()
    self:updateNoteButton()
    self:updateUndoButton()
    self:updateDigitButtons()
    self:updateDifficultyButton()
    self:updateStatus()
end

function JigsawScreen:getDifficultyButtonText()
    local label = DIFFICULTY_LABELS[self.board.difficulty] or self.board.difficulty
    return T(_("Difficulty: %1"), label)
end

function JigsawScreen:openDifficultyMenu()
    local menu
    local function selectDifficulty(level)
        if level ~= self.board.difficulty then
            generateWithProgress(self.board, level)
            self.plugin:saveState()
            self.board_widget:refresh()
            self:ensureShowButtonState()
            self:updateDigitButtons()
            self:updateStatus(T(_("Started a %1 game."), DIFFICULTY_LABELS[level] or level))
        else
            self:updateStatus()
        end
        self:updateDifficultyButton()
        if menu then UIManager:close(menu) end
        return true
    end
    local items = {}
    for _, level in ipairs(DIFFICULTY_ORDER) do
        items[#items + 1] = {
            text    = DIFFICULTY_LABELS[level] or level,
            checked = (level == self.board.difficulty),
            callback = function() return selectDifficulty(level) end,
        }
    end
    menu = Menu:new{
        title    = _("Select difficulty"),
        item_table = items,
        width    = math.floor(DeviceScreen:getWidth() * 0.7),
        height   = math.floor(DeviceScreen:getHeight() * 0.9),
        disable_footer_padding = true,
        show_parent = self,
    }
    UIManager:show(menu)
end

-- Hints: sudoku-common calls the irregular regions "regions" and describes
-- them as shaded; here they are outlined. Its "boxes" are the rows again
-- (1×9, see board.lua), so a box hint is a row hint.
function JigsawScreen:describeHintArea(step, cell)
    if step.unit_kind == "region" then
        return T(_("There is a cell you can solve in the outlined region around R%1C%2."), cell.r, cell.c)
    elseif step.unit_kind == "box" then
        return T(_("There is a cell you can solve in row %1."), cell.r)
    end
    return BaseScreen.describeHintArea(self, step, cell)
end

function JigsawScreen:describeHintReason(step, prereq, cell)
    if step.unit_kind == "box" then
        step = setmetatable({ unit_kind = "row" }, { __index = step })
    end
    return BaseScreen.describeHintReason(self, step, prereq, cell)
end

return JigsawScreen
