import json
import os
import sqlite3
import subprocess
import sys
import tempfile
import unittest
from contextlib import closing
from pathlib import Path


class ChessCLI(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.env = {**os.environ, "XDG_STATE_HOME": directory.name}

    def run_cli(self, *args, ok=True):
        result = subprocess.run(
            [sys.executable, "-m", "termchess", *args],
            cwd=Path(__file__).resolve().parents[1], env=self.env,
            text=True, capture_output=True, timeout=10,
        )
        self.assertEqual(result.returncode, 0 if ok else 1, result.stderr)
        return json.loads(result.stdout if ok else result.stderr)

    def new(self, opponent="agent"):
        return self.run_cli("new", "--opponent", opponent)["game"]

    def status(self, game):
        return self.run_cli("status", "--game", game, "--json")

    def test_new_ids_are_bare_and_existing_prefixed_saves_still_work(self):
        legacy = "aabbccddeeff"
        path = Path(self.env["XDG_STATE_HOME"]) / "termchess/games.sqlite3"
        path.parent.mkdir()
        with closing(sqlite3.connect(path)) as db, db:
            db.execute("""CREATE TABLE games (id TEXT PRIMARY KEY, opponent TEXT NOT NULL,
                       difficulty TEXT NOT NULL, revision INTEGER NOT NULL, history TEXT NOT NULL)""")
            db.execute("INSERT INTO games VALUES (?, 'agent', 'free', 0, '[]')", (f"g_{legacy}",))
        saved = self.run_cli("list", "--json")[0]
        self.assertEqual((saved["game"], saved["player_side"]), (legacy, "white"))
        self.move(legacy, "white", 0, "e4")
        self.assertEqual(self.status(f"g_{legacy}")["moves"], ["e4"])
        self.assertRegex(self.new(), r"^[0-9a-f]{12}$")

    def test_black_side_persists_and_engine_white_turn_is_reserved(self):
        game = self.run_cli("new", "--opponent", "engine", "--side", "black")["game"]
        state = self.status(game)
        self.assertEqual((state["player_side"], state["turn"]), ("black", "white"))
        self.assertEqual(self.move(game, "white", 0, "e4", ok=False)["error"], "engine_turn")
        self.assertEqual(self.status(game)["revision"], 0)

    def test_list_includes_saved_games_newest_first_with_current_state(self):
        self.assertEqual(self.run_cli("list", "--json"), [])
        first, second = self.new(), self.new("engine")
        self.move(first, "white", 0, "e4")
        saved = self.run_cli("list", "--json")
        self.assertEqual([item["game"] for item in saved], [second, first])
        self.assertEqual((saved[1]["last_move"], saved[1]["turn"], saved[1]["revision"]), ("e4", "black", 1))
        self.assertEqual((saved[0]["opponent"], saved[0]["difficulty"]), ("engine", "beginner"))

    def move(self, game, side, revision, move, *, ok=True):
        return self.run_cli("move", "--game", game, "--side", side,
                            "--expect-revision", str(revision), move, ok=ok)

    def test_agent_game_persists_and_does_not_cross_games(self):
        first, second = self.new(), self.new()
        self.assertIn("e4", [move["san"] for move in self.status(first)["legal_moves"]])
        self.move(first, "white", 0, "e2e4")
        self.assertEqual(self.move(first, "black", 1, "e5")["moves"], ["e4", "e5"])
        self.assertEqual(self.status(second)["moves"], [])

    def test_illegal_wrong_turn_and_stale_moves_do_not_write(self):
        game = self.new()
        self.assertEqual(self.move(game, "white", 0, "e5", ok=False)["error"], "illegal_move")
        self.assertEqual(self.move(game, "black", 0, "e5", ok=False)["error"], "wrong_turn")
        self.move(game, "white", 0, "e4")
        self.assertEqual(self.move(game, "black", 0, "e5", ok=False)["error"], "stale_revision")
        self.assertEqual(self.status(game)["moves"], ["e4"])

    def test_checkmate_ends_game(self):
        game = self.new()
        for n, move in enumerate(("f3", "e5", "g4", "Qh4#")):
            state = self.move(game, "black" if n % 2 else "white", n, move)
        self.assertEqual((state["result"], state["termination"], state["legal_moves"]),
                         ("0-1", "checkmate", []))
        self.assertEqual(self.move(game, "white", 4, "e4", ok=False)["error"], "game_over")

    def test_engine_turn_is_reserved_and_difficulty_is_per_game(self):
        first, second = self.new("engine"), self.new()
        self.move(first, "white", 0, "e4")
        self.assertEqual(self.move(first, "black", 1, "e5", ok=False)["error"], "engine_turn")
        state = self.run_cli("difficulty", "--game", first, "--expect-revision", "1", "challenge")
        self.assertEqual((state["difficulty"], state["revision"]), ("challenge", 2))
        self.assertEqual(self.status(second)["difficulty"], "free")

    def test_castling_and_promotion_survive_reload(self):
        for sequence, last in (
            (("e4", "e5", "Nf3", "Nc6", "Bc4", "Nf6", "O-O"), "O-O"),
            (("a4", "h5", "a5", "h4", "a6", "h3", "axb7", "hxg2", "b7a8q"), "bxa8=Q"),
        ):
            with self.subTest(last=last):
                game = self.new()
                for n, move in enumerate(sequence):
                    self.move(game, "black" if n % 2 else "white", n, move)
                self.assertEqual(self.status(game)["moves"][-1], last)

    def test_simultaneous_moves_only_commit_once(self):
        game = self.new()
        commands = [[sys.executable, "-m", "termchess", "move", "--game", game,
                     "--side", "white", "--expect-revision", "0", move] for move in ("e4", "d4")]
        with subprocess.Popen(commands[0], env=self.env, stdout=subprocess.PIPE,
                              stderr=subprocess.PIPE) as first:
            second = subprocess.run(commands[1], env=self.env, capture_output=True, timeout=10)
            first.communicate(timeout=10)
        self.assertEqual(sorted((first.returncode, second.returncode)), [0, 1])
        self.assertEqual(self.status(game)["revision"], 1)
