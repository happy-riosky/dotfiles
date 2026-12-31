import asyncio
import os
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import chess
from rich.cells import cell_len
from rich.color import Color
from rich.style import Style
from textual.widgets import Input, OptionList, Static

from termchess.game import Store
from termchess.tui import ChessApp, draw_board


class TerminalChess(unittest.IsolatedAsyncioTestCase):
    def setUp(self):
        directory = self.enterContext(tempfile.TemporaryDirectory())
        self.enterContext(patch.dict(os.environ, {"XDG_STATE_HOME": directory}))
        self.store = Store()
        self.engine = Path(directory) / "stockfish"
        self.engine.write_text(f"#!{sys.executable}\n" + '''
import sys

skill = None
white = False
for line in sys.stdin:
    command = line.strip()
    if command == 'uci':
        print('option name Skill Level type spin default 20 min 0 max 20\\nuciok', flush=True)
    elif command == 'isready':
        print('readyok', flush=True)
    elif command.startswith('setoption name Skill Level value '):
        skill = command.split()[-1]
    elif command.startswith('position startpos'):
        white = len(command.partition(' moves ')[2].split()) % 2 == 0
    elif command.startswith('go '):
        print('bestmove ' + ('d2d4' if white else {'0': 'e7e5', '8': 'c7c5', '20': 'e7e6'}[skill]), flush=True)
    elif command == 'quit':
        break
''')
        self.engine.chmod(0o700)
        self.enterContext(patch.dict(os.environ, {"TERMCHESS_STOCKFISH": str(self.engine)}))

    async def play_e4(self, app, pilot):
        await pilot.press("i", "e", "4", "enter")
        self.assertIn("e4", app.game.moves)

    async def wait_for_revision(self, game, revision):
        async with asyncio.timeout(4):
            while self.store.get(game.id).revision < revision:
                await asyncio.sleep(0.05)

    async def test_external_agent_updates_narrow_tui(self):
        game = self.store.new("agent")
        app = ChessApp(self.store, game)
        async with app.run_test(size=(28, 17)) as pilot:
            self.assertEqual({cell_len(row) for row in draw_board(game.board).plain.splitlines()[:8]}, {26})
            await self.play_e4(app, pilot)
            self.assertTrue(app.query_one(Input).disabled)
            proc = await asyncio.create_subprocess_exec(
                sys.executable, "-m", "termchess", "move", "--game", game.id,
                "--side", "black", "--expect-revision", "1", "e5", stdout=asyncio.subprocess.DEVNULL,
            )
            self.assertEqual(await asyncio.wait_for(proc.wait(), 5), 0)
            async with asyncio.timeout(3):
                while app.game.revision < 2:
                    await pilot.pause(0.05)
            self.assertEqual(app.game.moves, ["e4", "e5"])
            self.assertIn("e5", app.query_one("#history", Static).render().plain)
            await pilot.press("i")
            self.assertTrue(app.query_one(Input).has_focus)

    async def test_engine_automatically_responds_at_selected_difficulty(self):
        game = self.store.new("engine")
        app = ChessApp(self.store, game, unicode=True)
        async with app.run_test() as pilot:
            await pilot.press("d")
            self.assertEqual(app.game.difficulty, "normal")
            await self.play_e4(app, pilot)
            await self.wait_for_revision(game, 3)
            self.assertEqual(self.store.get(game.id).moves, ["e4", "c5"])

    async def test_engine_resumes_black_turn_after_tui_reopens(self):
        game = self.store.new("engine")
        saved = self.store.move(game.id, "white", 0, "e4")
        async with ChessApp(self.store, saved).run_test():
            await self.wait_for_revision(game, 2)
            self.assertEqual(self.store.get(game.id).moves, ["e4", "e5"])

    async def test_engine_thinking_does_not_move_board_or_history(self):
        for size in ((74, 19), (30, 16)):
            with self.subTest(size=size):
                game = self.store.new("engine")
                app = ChessApp(self.store, game)
                ready = asyncio.Event()
                release = asyncio.Event()

                async def reply(_game):
                    ready.set()
                    await release.wait()
                    return chess.Move.from_uci("e7e5")

                with patch("termchess.tui.suggest", reply):
                    async with app.run_test(size=size) as pilot:
                        status = app.query_one("#status", Static)
                        widgets = [status, app.query_one("#board"), app.query_one("#history")]
                        before = [widget.region for widget in widgets]
                        await self.play_e4(app, pilot)
                        await asyncio.wait_for(ready.wait(), 3)
                        await pilot.pause()
                        self.assertEqual([widget.region for widget in widgets], before)
                        self.assertIn("Stockfish thinking", status.render().plain)
                        release.set()
                        await self.wait_for_revision(game, 2)
                        await pilot.pause()
                        self.assertEqual([widget.region for widget in widgets], before)
                        self.assertIn("White to move", status.render().plain)

    async def test_engine_opens_for_white_and_black_can_play_on_flipped_board(self):
        game = self.store.new("engine", player_side="black")
        app = ChessApp(self.store, self.store.get(game.id), unicode=True)
        async with app.run_test() as pilot:
            await self.wait_for_revision(game, 1)
            self.assertEqual(app.game.moves, ["d4"])
            rendered = app.query_one("#board", Static).render().plain.splitlines()
            self.assertTrue(rendered[0].startswith("1  ♖"))
            self.assertEqual(rendered[-1].strip(), "h  g  f  e  d  c  b  a")
            await pilot.press("enter", "k", "k", "enter")
            self.assertEqual(self.store.get(game.id).moves[:2], ["d4", "e5"])

    async def test_agent_suggestion_is_read_only_and_missing_engine_does_not_write(self):
        game = self.store.new("agent", "beginner")
        self.store.move(game.id, "white", 0, "e4")
        command = [sys.executable, "-m", "termchess", "suggest", "--game", game.id]
        for engine_path, code, output in (
            (str(self.engine), 0, b'"san": "e5"'),
            (str(self.engine) + "-missing", 1, b'"error": "missing_engine"'),
        ):
            proc = await asyncio.create_subprocess_exec(
                *command, env={**os.environ, "TERMCHESS_STOCKFISH": engine_path},
                stdout=asyncio.subprocess.PIPE, stderr=asyncio.subprocess.PIPE,
            )
            stdout, stderr = await asyncio.wait_for(proc.communicate(), 5)
            self.assertEqual(proc.returncode, code, stderr)
            self.assertIn(output, stdout if code == 0 else stderr)
        self.assertEqual(self.store.get(game.id).revision, 1)

    async def test_normal_mode_moves_cursor_and_plays_a_move(self):
        game = self.store.new("agent")
        app = ChessApp(self.store, game)
        async with app.run_test(size=(28, 17)) as pilot:
            await pilot.press("ctrl+q")
            self.assertNotIn("ctrl+q", app.active_bindings)
            self.assertEqual(app.cursor, chess.E2)
            await pilot.press("h", "l", "enter", "k", "k", "enter")
            self.assertEqual(self.store.get(game.id).moves, ["e4"])
            await pilot.press("q")
            self.assertFalse(app.is_running)

    async def test_selected_square_fills_while_cursor_remains_on_it(self):
        app = ChessApp(self.store, self.store.new("agent"))
        async with app.run_test() as pilot:
            board = app.query_one("#board", Static)
            before = board.render()
            await pilot.press("enter")
            after = board.render()
            self.assertEqual(before.plain, after.plain)
            cursor = after.plain.index("[")
            selected_colors = [Style.parse(str(span.style)).bgcolor.triplet
                               for span in after.spans if cursor <= span.start < cursor + 3]
            self.assertEqual(selected_colors, [Color.parse("#783d18").triplet] * 3)
            await pilot.press("k")
            self.assertEqual(board.render().plain.splitlines()[6][14:17], f" {after.plain[cursor + 1]} ")
            await pilot.press("j")
            await pilot.press("escape")
            self.assertEqual(board.render().spans, before.spans)

    async def test_n_cycles_white_pieces_without_changing_selection(self):
        app = ChessApp(self.store, self.store.new("agent"))
        async with app.run_test() as pilot:
            await pilot.press("enter", "n")
            self.assertEqual(app.cursor, chess.F2)
            self.assertEqual(app.selected, chess.E2)
            await pilot.press("n", "n", "n")
            self.assertEqual(app.cursor, chess.A1)
            self.assertEqual(app.selected, chess.E2)

    async def test_last_move_fills_both_squares_without_extra_symbols(self):
        game = self.store.new("agent")
        game = self.store.move(game.id, "white", 0, "e4")
        board = draw_board(game.board, unicode=True)
        rows = board.plain.splitlines()
        self.assertEqual(rows[6][14:17], "   ")
        self.assertEqual(rows[4][14:17], " ♙ ")
        for row in (4, 6):
            start = row * 27 + 14
            colors = [Style.parse(str(span.style)).bgcolor.triplet
                      for span in board.spans if start <= span.start < start + 3]
            self.assertEqual(colors, [Color.parse("#99632f").triplet] * 3)
        cursor = draw_board(game.board, unicode=True, cursor=chess.E4)
        self.assertEqual(cursor.plain.splitlines()[4][14:17], "[♙]")
        cursor_style = next(span.style for span in cursor.spans if span.start == 4 * 27 + 14)
        self.assertEqual(Style.parse(cursor_style).bgcolor.triplet, Color.parse("#99632f").triplet)

    async def test_resume_picker_selects_game_without_creating_one(self):
        from termchess.tui import ResumeApp

        first = self.store.new("agent")
        self.store.new("engine")
        app = ResumeApp(self.store.list())
        async with app.run_test() as pilot:
            await pilot.press("j", "enter")
        self.assertEqual(app.return_value, first.id)
        self.assertEqual(len(self.store.list()), 2)

    async def test_resume_picker_compact_rows_scroll_without_a_scrollbar(self):
        from termchess.tui import ResumeApp

        for _ in range(12):
            self.store.new("engine", player_side="black")
        games = self.store.list()
        app = ResumeApp(games)
        async with app.run_test(size=(28, 10)) as pilot:
            options = app.query_one(OptionList)
            line = options.get_option_at_index(0).prompt.plain
            self.assertIn(games[0].id, line)
            self.assertNotIn("\n", line)
            self.assertLessEqual(cell_len(line), options.content_size.width)
            self.assertEqual(options.styles.scrollbar_size_vertical, 0)
            await pilot.press(*("j",) * 10)
            self.assertGreater(options.scroll_offset.y, 0)
            self.assertEqual(app.query_one("#save-count", Static).render().plain, "11 / 12")
            await pilot.press("enter")
        self.assertEqual(app.return_value, games[10].id)

    async def test_resume_picker_keeps_last_move_visible_in_narrow_panes(self):
        from termchess.tui import ResumeApp

        game = self.store.new("agent")
        game = self.store.move(game.id, "white", 0, "e4")
        app = ResumeApp([game, self.store.new("engine")])
        async with app.run_test(size=(70, 18)) as pilot:
            options = app.query_one(OptionList)
            self.assertIn("Last: e4", options.get_option_at_index(0).prompt.plain)
            self.assertIn("Last: —", options.get_option_at_index(1).prompt.plain)
            await pilot.resize_terminal(28, 10)
            line = options.get_option_at_index(0).prompt.plain
            self.assertIn(game.id, line)
            self.assertIn("e4", line)
            self.assertLessEqual(cell_len(line), options.content_size.width)

    async def test_insert_mode_keeps_letters_and_escape_returns_to_board(self):
        app = ChessApp(self.store, self.store.new("agent"))
        async with app.run_test() as pilot:
            await pilot.press("i", "q", "d", "k", "t", "n")
            self.assertEqual(app.query_one(Input).value, "qdktn")
            await pilot.press("escape", "k")
            self.assertTrue(app.query_one(Input).disabled)
            self.assertEqual(app.cursor, chess.E3)

    async def test_board_palette_defaults_to_walnut_and_cycles_without_changing_game(self):
        game = self.store.new("agent")
        app = ChessApp(self.store, game)
        async with app.run_test(size=(28, 17)) as pilot:
            board = app.query_one("#board", Static)
            ui_theme = app.theme
            for name, light, dark in (
                ("Walnut", "#b19b80", "#716057"),
                ("Sage", "#929f87", "#586c60"),
                ("Slate", "#929bb6", "#545e7c"),
                ("Walnut", "#b19b80", "#716057"),
            ):
                colors = (Style.parse(str(span.style)).bgcolor for span in board.render().spans)
                backgrounds = {color.triplet for color in colors if color is not None}
                await pilot.press("?")
                self.assertIn(name, app.screen.query_one("#commands", Static).render().plain)
                await pilot.press("escape")
                self.assertIn(Color.parse(light).triplet, backgrounds)
                self.assertIn(Color.parse(dark).triplet, backgrounds)
                await pilot.press("t")
            self.assertEqual(app.theme, ui_theme)
            self.assertEqual(self.store.get(game.id).revision, 0)

    async def test_zen_cycles_layout_and_help_does_not_clear_selection(self):
        app = ChessApp(self.store, self.store.new("agent"))
        async with app.run_test(size=(80, 32)) as pilot:
            self.assertFalse(app.query("#keys"))
            history = app.query_one("#history")
            status = app.query_one("#status")
            layout = app.query_one("#layout")
            self.assertEqual(layout.region.width, 52)
            await pilot.press("enter", "z")
            self.assertEqual((history.display, status.display, layout.region.width), (False, True, 26))
            await pilot.press("z", "?")
            self.assertIn("Immersion", app.screen.query_one("#commands", Static).render().plain)
            await pilot.press("escape")
            self.assertEqual(app.selected, chess.E2)
            self.assertEqual((history.display, status.display, layout.region.height), (False, False, 9))
            await pilot.press("z")
            self.assertEqual((history.display, status.display, layout.region.width), (True, True, 52))

    async def test_illegal_board_move_keeps_layout_fixed(self):
        app = ChessApp(self.store, self.store.new("agent"))
        async with app.run_test(size=(30, 16)) as pilot:
            status = app.query_one("#status", Static)
            widgets = [status, app.query_one("#board"), app.query_one("#history")]
            before = [widget.region for widget in widgets]
            await pilot.press("enter", "k", "k", "k", "enter")
            self.assertEqual([widget.region for widget in widgets], before)
            self.assertIn("Illegal move", status.render().plain)
            self.assertEqual(app.selected, chess.E2)
            await pilot.press("escape")
            self.assertEqual([widget.region for widget in widgets], before)
            self.assertIn("White to move", status.render().plain)

    async def test_notation_overlay_keeps_layout_fixed_and_preserves_invalid_input(self):
        for size in ((74, 19), (30, 16), (30, 12)):
            with self.subTest(size=size):
                app = ChessApp(self.store, self.store.new("agent"))
                async with app.run_test(size=size) as pilot:
                    def regions():
                        return [app.query_one(selector).region for selector in ("#status", "#board", "#history")]

                    before = regions()
                    self.assertEqual(before[1].y - before[0].bottom, 1)
                    bar = app.query_one("#notation")
                    self.assertFalse(bar.display)
                    await pilot.press("i", "e", "5", "enter")
                    self.assertEqual(regions(), before)
                    self.assertEqual(bar.region.y, min(before[2].bottom, size[1] - 1))
                    self.assertEqual((bar.region.x, bar.region.width), (before[2].x, before[2].width))
                    self.assertEqual(app.query_one(Input).value, "e5")
                    self.assertIn("Illegal move", app.query_one("#notation-hint", Static).render().plain)
                    await pilot.press("escape")
                    self.assertEqual(regions(), before)
                    self.assertFalse(bar.display)

    async def test_notation_anchors_under_board_when_history_is_hidden(self):
        app = ChessApp(self.store, self.store.new("agent"))
        async with app.run_test(size=(74, 19)) as pilot:
            board = app.query_one("#board")
            bar = app.query_one("#notation")
            for _ in range(2):
                await pilot.press("z")
                before = board.region
                await pilot.press("i", "d", "3")
                self.assertEqual(board.region, before)
                self.assertEqual((bar.region.x, bar.region.y, bar.region.width),
                                 (before.x, before.bottom, before.width))
                await pilot.press("escape")

    async def test_tinty_palette_and_accent_are_loaded_at_startup(self):
        root = self.engine.parent
        data = root / "tinted-theming/tinty"
        schemes = data / "repos/schemes/base16"
        schemes.mkdir(parents=True)
        (data / "current_scheme").write_text("base16-test-light\n")
        (data / "accent-slot").write_text("0e\n")
        palette = {"00": "#fdf6e3", "01": "#f4f0d9", "02": "#e6e2cc",
                   "05": "#5c6a72", "08": "#f85552", "0a": "#dfa000",
                   "0d": "#3a94c5", "0e": "#a11381"}
        (schemes / "test-light.yaml").write_text("\n".join(
            f'  base{slot.upper()}: "{color}" # test' for slot, color in palette.items()
        ))
        with patch.dict(os.environ, {"XDG_DATA_HOME": str(root), "XDG_CONFIG_HOME": str(root)}):
            app = ChessApp(self.store, self.store.new("agent"))
        async with app.run_test():
            theme = app.get_theme(app.theme)
            self.assertEqual((theme.background, theme.primary, theme.dark),
                             (palette["00"], palette["0e"], False))
            self.assertEqual(app.query_one("#status").styles.background.hex.lower(), palette["01"])
            self.assertEqual(app.query_one("#notation").styles.background.hex.lower(), palette["01"])

    async def test_board_promotion_prompts_for_piece(self):
        game = self.store.new("agent")
        for revision, move in enumerate(("a4", "h5", "a5", "h4", "a6", "h3", "axb7", "hxg2")):
            game = self.store.move(game.id, game.turn, revision, move)
        app = ChessApp(self.store, game)
        app.cursor = chess.B7
        async with app.run_test() as pilot:
            await pilot.press("enter", "h", "k", "enter")
            self.assertEqual(app.query_one(Input).value, "b7a8")
            await pilot.press("n", "enter")
            self.assertEqual(self.store.get(game.id).moves[-1], "bxa8=N")

    async def test_layout_centers_and_reflows_history(self):
        app = ChessApp(self.store, self.store.new("agent"))
        async with app.run_test(size=(80, 32)) as pilot:
            layout = app.query_one("#layout")
            table = app.query_one("#table")
            history = app.query_one("#history")
            self.assertLessEqual(abs(2 * layout.region.x + layout.region.width - 80), 1)
            self.assertLessEqual(abs(2 * layout.region.y + layout.region.height - 32), 1)
            self.assertGreaterEqual(history.region.x, table.region.right)
            await pilot.resize_terminal(28, 17)
            self.assertGreaterEqual(history.region.y, table.region.bottom)
            self.assertLessEqual(history.region.bottom, 17)

    async def test_history_pages_back_from_latest_move(self):
        game = self.store.new("agent")
        for revision, move in enumerate(("e4", "e5", "Nf3", "Nc6", "Bb5", "a6")):
            game = self.store.move(game.id, game.turn, revision, move)
        app = ChessApp(self.store, game)
        async with app.run_test(size=(28, 17)) as pilot:
            history = app.query_one("#history", Static)
            self.assertIn("a6", history.render().plain)
            self.assertNotIn("e4", history.render().plain)
            self.assertEqual(history.render().plain.splitlines()[0], "Move history")
            await pilot.press("left_square_bracket")
            self.assertIn("e4", history.render().plain)
            await pilot.press("right_square_bracket")
            self.assertIn("a6", history.render().plain)
