import sqlite3

import chess
from rich.text import Text
from textual import events
from textual.app import App, ComposeResult
from textual.binding import Binding
from textual.containers import Horizontal, Vertical, VerticalScroll
from textual.screen import ModalScreen
from textual.widgets import Input, OptionList, Static
from textual.widgets.option_list import Option

from .engine import suggest
from .game import LEVELS, Game, GameError, Store
from .palette import BOARD_PALETTES, FRAPPE, load_theme

NERD = dict(zip("knpqrb", "\U000f0857\U000f0858\U000f0859\U000f085a\U000f085b\U000f085c"))
UNICODE = dict(zip("KQRBNPkqrbnp", "♔♕♖♗♘♙♚♛♜♝♞♟"))


def draw_board(board, unicode=False, *, palette=BOARD_PALETTES[0], check_color=FRAPPE["08"],
               cursor=None, selected=None, flipped=False):
    _, light, dark, accent, selected_bg, move_bg = palette
    last = board.peek() if board.move_stack else None
    changed = {last.from_square, last.to_square} if last else set()
    checked = board.king(board.turn) if board.is_check() else None
    out = Text(no_wrap=True)
    ranks = range(8) if flipped else range(7, -1, -1)
    files = range(7, -1, -1) if flipped else range(8)
    for rank in ranks:
        out.append(f"{rank + 1} ", style="dim")
        for file in files:
            square = chess.square(file, rank)
            piece = board.piece_at(square)
            glyph = " "
            if piece:
                glyph = UNICODE[piece.symbol()] if unicode else NERD[piece.symbol().lower()]
            bg = light if (rank + file) % 2 else dark
            if square == selected:
                bg = selected_bg
            elif square in changed:
                bg = move_bg
            fg = "#fffbf1" if piece and piece.color else "#141822"
            if square == cursor:
                left, right = "[", "]"
            elif square == checked:
                left, right = "▏", "▕"
            else:
                left, right = " ", " "
            marker = check_color if square == checked else "#ffffff" if square == cursor else accent
            out.append(left, style=f"{marker} on {bg}")
            out.append(glyph, style=f"{fg} on {bg}")
            out.append(right, style=f"{marker} on {bg}")
        out.append("\n")
    out.append("   " + "  ".join(chess.FILE_NAMES[file] for file in files), style="dim")
    return out


class ResumeApp(App[str], inherit_bindings=False):
    WIDTH = 48
    CSS = """
    Screen { align: center middle; }
    Vertical { width: 100%; max-width: 48; height: auto; max-height: 100%; padding: 0 1; }
    #save-header { height: 1; color: $primary; }
    #save-title { width: 1fr; text-style: bold; }
    #save-count { width: auto; }
    OptionList { height: auto; max-height: 80vh; border: none; padding: 0;
                 background: $background; scrollbar-size-vertical: 0; }
    """
    BINDINGS = [
        Binding("j", "next_save", "Next"),
        Binding("k", "previous_save", "Previous"),
        Binding("q,escape", "quit", "Cancel"),
    ]

    def __init__(self, games: list[Game]):
        super().__init__()
        self.games = games
        theme = load_theme()
        self.register_theme(theme)
        self.theme = theme.name

    def compose(self) -> ComposeResult:
        with Vertical():
            with Horizontal(id="save-header"):
                yield Static("Saved games", id="save-title")
                yield Static(id="save-count")
            yield OptionList(*(Option(self.save_label(game, self.size.width), id=game.id) for game in self.games))

    def save_label(self, game, width):
        available = min(width, self.WIDTH) - 2
        summary = game.summary()
        opponent = "CPU" if game.opponent == "engine" else "AGT"
        side = game.player_side[0].upper()
        last = summary["last_move"] or "—"
        result = summary["result"]
        state = result or "In play"
        wide = f"{game.id}  {opponent} {side}  {state:<7}  Last: {last}"
        if len(wide) <= available:
            return Text(wide, no_wrap=True, overflow="crop")

        label = Text(f"{game.id} {side} {last}", no_wrap=True, overflow="crop")
        for extra in (result, opponent, None if result else "Live"):
            if extra and len(label) + 1 + len(extra) <= available:
                label.append(f" {extra}", style="bold" if extra == result else "dim")
        return label

    def on_resize(self, event: events.Resize):
        if self.is_mounted:
            self.update_save_labels(event.size.width)

    def update_save_labels(self, width):
        options = self.query_one(OptionList)
        for index, game in enumerate(self.games):
            options.replace_option_prompt_at_index(index, self.save_label(game, width))

    def on_mount(self):
        self.update_save_labels(self.size.width)
        if self.games:
            self.query_one(OptionList).highlighted = 0
        self.query_one("#save-count", Static).update(f"{int(bool(self.games))} / {len(self.games)}")

    def on_option_list_option_highlighted(self, event: OptionList.OptionHighlighted):
        self.query_one("#save-count", Static).update(f"{event.option_index + 1} / {len(self.games)}")

    def action_next_save(self):
        self.query_one(OptionList).action_cursor_down()

    def action_previous_save(self):
        self.query_one(OptionList).action_cursor_up()

    def on_option_list_option_selected(self, event: OptionList.OptionSelected):
        self.exit(event.option.id)


class CommandHelp(ModalScreen):
    CSS = """
    CommandHelp { align: center middle; }
    CommandHelp VerticalScroll { width: 100%; max-width: 40; height: auto;
                                 max-height: 100%; border: round $primary;
                                 background: $surface; scrollbar-size-vertical: 1; }
    """
    BINDINGS = [Binding("escape,question_mark", "dismiss", "Close", priority=True)]

    def __init__(self, board_name):
        super().__init__()
        self.board_name = board_name

    def compose(self) -> ComposeResult:
        with VerticalScroll():
            yield Static(
                "[b]Commands[/b]\n"
                "hjkl / arrows  Move cursor\n"
                "n              Next own piece\n"
                "Enter          Select / place\n"
                "i / Esc        Notation / cancel\n"
                "d              Difficulty\n"
                f"t              Palette: {self.board_name}\n"
                "r              Retry engine\n"
                "\\[ / ]          Move history\n"
                "z              Immersion\n"
                "q              Quit\n"
                "? / Esc        Close help",
                id="commands",
            )


class ChessApp(App, inherit_bindings=False):
    CSS = """
    #viewport { align: center middle; scrollbar-size-vertical: 1; }
    #layout { width: 52; height: auto; }
    #body { layout: horizontal; height: auto; }
    .compact #body { layout: vertical; }
    #table { width: 26; height: auto; }
    #ledger { width: 24; height: auto; margin-left: 2; }
    #history { height: 8; }
    #ledger-end { height: 1; }
    #layout.compact, #layout.immersive { width: 26; }
    .compact #ledger { width: 26; margin-left: 0; }
    .compact #history { height: 3; }
    #notation { display: none; overlay: screen; position: absolute; width: 100%; height: 1;
                background: $surface; color: $foreground; }
    #notation-label, #notation-hint { width: auto; height: 1; }
    #notation-label { color: $primary; }
    #notation-hint { padding-right: 1; max-width: 55%; }
    #move, #move:focus { width: 1fr; height: 1; padding: 0; border: none;
                        background: $surface; color: $foreground; }
    #board { height: 9; }
    #status { height: 2; margin-bottom: 1; background: $surface; }
    """
    BINDINGS = [
        Binding("h,left", "cursor(-1,0)", "Left"),
        Binding("j,down", "cursor(0,-1)", "Down"),
        Binding("k,up", "cursor(0,1)", "Up"),
        Binding("l,right", "cursor(1,0)", "Right"),
        Binding("n", "next_piece", "Next own piece"),
        Binding("enter", "select_square", "Select"),
        Binding("escape", "normal", "Normal", priority=True),
        Binding("i", "insert", "Enter notation"),
        Binding("d", "difficulty", "Difficulty"),
        Binding("t", "board_palette", "Board palette"),
        Binding("r", "retry", "Retry engine"),
        Binding("q", "quit", "Quit"),
        Binding("z", "immersion", "Immersion"),
        Binding("question_mark", "commands", "Commands"),
        Binding("left_square_bracket", "history(-1)", "Older moves"),
        Binding("right_square_bracket", "history(1)", "Newer moves"),
    ]

    def __init__(self, store: Store, game: Game, *, unicode=False):
        super().__init__()
        self.store = store
        self.game = game
        self.unicode = unicode
        self.palette = load_theme()
        self.register_theme(self.palette)
        self.theme = self.palette.name
        self.board_palette_index = 0
        self.cursor = chess.E2 if game.player_side == "white" else chess.E7
        self.selected = None
        self.inserting = False
        self.engine_busy = False
        self.failed_revision = None
        self.history_back = 0
        self.immersion = 0
        self.notice_text = ""

    def compose(self) -> ComposeResult:
        with VerticalScroll(id="viewport"), Vertical(id="layout"):
            yield Static(id="status", markup=False)
            with Vertical(id="body"):
                with Vertical(id="table"):
                    yield Static(id="board")
                with Vertical(id="ledger"):
                    yield Static(id="history", markup=False)
                    yield Static(id="ledger-end")
        with Horizontal(id="notation"):
            yield Static(" SAN › ", id="notation-label")
            yield Input(select_on_focus=False, id="move")
            yield Static(id="notation-hint", markup=False)

    def on_mount(self):
        self.set_layout(self.size)
        self.redraw()
        self.set_interval(0.3, self.refresh_game)

    def on_resize(self, event: events.Resize):
        if self.is_mounted:
            self.set_layout(event.size)
            self.redraw()

    def set_layout(self, size):
        self.board_screen.query_one("#layout").set_class(size.width < 53, "compact")

    @property
    def board_screen(self):
        return self.screen_stack[0]

    def redraw_status(self):
        game = self.game
        outcome = game.board.outcome()
        turn = f"{game.turn.title()} to move"
        if outcome:
            turn = f"{outcome.result()} · {outcome.termination.name.lower().replace('_', ' ')}"
        elif game.board.is_check():
            turn += " · check"
        if self.engine_busy and game.engine_turn and not outcome:
            turn = "Stockfish thinking…" + (" · check" if game.board.is_check() else "")
        last = game.moves[-1] if game.moves else "—"
        mode = "Stockfish" if game.opponent == "engine" else "Agent"
        screen = self.board_screen
        layout = screen.query_one("#layout")
        narrow = layout.has_class("compact") or self.immersion != 0
        width = 26 if narrow else 52
        metadata = f"{mode} / {game.difficulty}"
        if len(metadata) + len(game.id) >= width:
            mode = "CPU" if game.opponent == "engine" else "Agent"
            level = {"beginner": "beg.", "challenge": "chall."}.get(game.difficulty, game.difficulty)
            metadata = f"{mode}/{level}"
        turn_color = self.palette.error if game.board.is_check() and not outcome else self.palette.primary
        if self.notice_text:
            turn = self.notice_text
            turn_color = self.palette.error
        title = Text(turn, style=f"bold {turn_color}", no_wrap=True, overflow="ellipsis")
        latest = f"Last: {last}"
        if self.game.player_side == "black":
            latest = "You: Black" if narrow else f"You: Black · {latest}"
        if len(turn) + len(latest) < width:
            title.append(latest.rjust(width - len(turn)), style="dim")
        title.append(f"\n{metadata}", style="dim")
        title.append(game.id.rjust(width - len(metadata)), style="dim")
        status = screen.query_one("#status", Static)
        status.update(title)
        status.display = self.immersion != 2

    def redraw(self):
        self.redraw_status()
        screen = self.board_screen
        layout = screen.query_one("#layout")
        screen.query_one("#history").display = self.immersion == 0
        screen.query_one("#ledger").display = self.immersion == 0
        layout.set_class(self.immersion != 0, "immersive")
        self.redraw_board()
        self.redraw_history()
        move_input = screen.query_one(Input)
        move_input.disabled = not self.inserting
        screen.query_one("#notation").display = self.inserting
        if self.inserting:
            self.call_after_refresh(self.place_notation)
            if not move_input.has_focus:
                move_input.focus()

    def place_notation(self):
        if not self.inserting:
            return
        screen = self.board_screen
        if self.immersion:
            target = screen.query_one("#board").region
            y = target.bottom
        else:
            target = screen.query_one("#ledger-end").region
            y = target.y
        # In very short panes, overlay the last visible row instead of shifting the board.
        bar = screen.query_one("#notation")
        bar.styles.offset = (target.x, max(0, min(y, self.size.height - 1)))
        bar.styles.width = target.width

    def action_immersion(self):
        self.immersion = (self.immersion + 1) % 3
        self.redraw()

    def action_commands(self):
        self.push_screen(CommandHelp(BOARD_PALETTES[self.board_palette_index][0]))

    def redraw_board(self):
        self.board_screen.query_one("#board", Static).update(draw_board(
            self.game.board, self.unicode, palette=BOARD_PALETTES[self.board_palette_index],
            check_color=self.palette.error,
            cursor=None if self.inserting else self.cursor, selected=self.selected,
            flipped=self.game.player_side == "black",
        ))

    def action_board_palette(self):
        self.board_palette_index = (self.board_palette_index + 1) % len(BOARD_PALETTES)
        self.redraw()

    def history_rows(self):
        return 2 if self.board_screen.query_one("#layout").has_class("compact") else 6

    def redraw_history(self):
        moves = self.game.moves
        rows = self.history_rows()
        turns = (len(moves) + 1) // 2
        self.history_back = min(self.history_back, max(0, turns - rows))
        end = turns - self.history_back
        text = Text("Move history", no_wrap=True, overflow="crop")
        text.stylize(f"bold {self.palette.primary}")
        if not self.board_screen.query_one("#layout").has_class("compact"):
            text.append("\n     White   Black", style="dim")
        if not moves:
            text.append("\nNo moves yet", style="dim")
        for turn in range(max(0, end - rows), end):
            index = turn * 2
            text.append(f"\n{turn + 1:>3}. ", style="dim")
            for ply, move in enumerate(moves[index:index + 2], start=index):
                style = f"bold {self.palette.primary}" if ply == len(moves) - 1 else ""
                text.append(f"{move:<8}" if ply == index else move, style=style)
        self.board_screen.query_one("#history", Static).update(text)

    def action_history(self, direction):
        self.history_back = max(0, self.history_back - direction * self.history_rows())
        self.redraw_history()

    def check_action(self, action, parameters):
        if isinstance(self.screen, CommandHelp):
            return False
        if self.inserting and action != "normal":
            return False
        return True

    def action_cursor(self, dx, dy):
        if self.game.player_side == "black":
            dx, dy = -dx, -dy
        file = min(7, max(0, chess.square_file(self.cursor) + dx))
        rank = min(7, max(0, chess.square_rank(self.cursor) + dy))
        self.cursor = chess.square(file, rank)
        self.redraw_board()

    def action_next_piece(self):
        white = self.game.player_side == "white"
        pieces = self.game.board.occupied_co[white]
        scan = chess.scan_forward if white else chess.scan_reversed
        ahead = (square for square in scan(pieces) if (square > self.cursor if white else square < self.cursor))
        self.cursor = next(ahead, next(scan(pieces)))
        self.redraw_board()

    def action_normal(self):
        self.inserting = False
        self.selected = None
        self.board_screen.query_one(Input).value = ""
        self.notice("")
        self.redraw()

    def action_insert(self):
        if self.game.turn != self.game.player_side or self.game.board.outcome():
            return
        self.inserting = True
        self.selected = None
        self.notation_hint()
        self.redraw()

    def notation_hint(self, message=None):
        hint = message or "↵ · Esc"
        self.board_screen.query_one("#notation-hint", Static).update(Text(hint, no_wrap=True, overflow="crop"))

    def action_select_square(self):
        board = self.game.board
        if self.game.turn != self.game.player_side or board.outcome():
            return
        if self.cursor == self.selected:
            self.action_normal()
        elif board.color_at(self.cursor) == board.turn:
            self.selected = self.cursor
            self.notice("")
            self.redraw_board()
        elif self.selected is not None:
            move = chess.Move(self.selected, self.cursor)
            if chess.Move(self.selected, self.cursor, promotion=chess.QUEEN) in board.legal_moves:
                self.action_insert()
                entry = self.board_screen.query_one(Input)
                entry.value = move.uci()
                entry.cursor_position = len(entry.value)
                self.notation_hint("q/r/b/n")
            else:
                self.submit_move(move.uci())

    def notice(self, text):
        self.notice_text = text
        self.redraw_status()

    def refresh_game(self):
        try:
            latest = self.store.get(self.game.id, after=self.game.revision)
        except (GameError, sqlite3.Error) as error:
            self.notice(str(error))
            return
        if latest:
            if latest.moves != self.game.moves:
                self.inserting = False
                self.selected = None
                self.history_back = 0
                self.board_screen.query_one(Input).value = ""
            self.game = latest
            self.notice("")
            self.redraw()
        game = self.game
        if (game.engine_turn and not game.board.outcome()
                and not self.engine_busy and self.failed_revision != game.revision):
            self.engine_busy = True
            self.redraw_status()
            self.run_worker(self.engine_reply(game))

    async def engine_reply(self, game):
        try:
            move = await suggest(game)
            self.store.move(game.id, game.turn, game.revision, move.uci(), engine=True)
        except (GameError, sqlite3.Error) as error:
            if getattr(error, "code", None) != "stale_revision":
                self.failed_revision = game.revision
                self.notice(f"r: retry · {error}")
        finally:
            self.engine_busy = False
            self.redraw_status()
        self.refresh_game()

    def on_input_submitted(self, event: Input.Submitted):
        if event.value.strip():
            self.submit_move(event.value)

    def submit_move(self, notation):
        try:
            self.store.move(self.game.id, self.game.player_side, self.game.revision, notation)
        except (GameError, sqlite3.Error) as error:
            self.refresh_game()
            message = "Illegal move" if getattr(error, "code", None) == "illegal_move" else str(error)
            if self.inserting:
                self.notation_hint(message)
            else:
                self.notice(message)
        else:
            self.refresh_game()

    def action_difficulty(self):
        levels = (*LEVELS, "free") if self.game.opponent == "agent" else LEVELS
        next_level = levels[(levels.index(self.game.difficulty) + 1) % len(levels)]
        try:
            self.store.difficulty(self.game.id, self.game.revision, next_level)
            self.refresh_game()
        except (GameError, sqlite3.Error) as error:
            self.notice(str(error))

    def action_retry(self):
        self.failed_revision = None
        self.refresh_game()
