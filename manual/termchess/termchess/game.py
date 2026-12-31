import json
import os
import sqlite3
from contextlib import contextmanager
from dataclasses import dataclass
from pathlib import Path
from uuid import uuid4

import chess

LEVELS = ("beginner", "normal", "challenge")


class GameError(Exception):
    def __init__(self, code, message):
        super().__init__(message)
        self.code = code


@dataclass
class Game:
    stored_id: str
    opponent: str
    difficulty: str
    revision: int
    board: chess.Board
    moves: list[str]
    player_side: str = "white"

    @property
    def id(self):
        return self.stored_id.removeprefix("g_")

    @property
    def turn(self):
        return "white" if self.board.turn else "black"

    @property
    def engine_turn(self):
        return self.opponent == "engine" and self.turn != self.player_side

    def summary(self):
        outcome = self.board.outcome()
        return {
            "game": self.id, "opponent": self.opponent, "difficulty": self.difficulty,
            "revision": self.revision, "turn": self.turn, "player_side": self.player_side,
            "result": outcome.result() if outcome else None,
            "last_move": self.moves[-1] if self.moves else None,
        }

    def snapshot(self):
        outcome = self.board.outcome()
        return {
            "game": self.id, "opponent": self.opponent, "difficulty": self.difficulty,
            "revision": self.revision, "fen": self.board.fen(), "turn": self.turn, "player_side": self.player_side,
            "moves": self.moves, "check": self.board.is_check(),
            "result": outcome.result() if outcome else None,
            "termination": outcome.termination.name.lower() if outcome else None,
            "legal_moves": [] if outcome else [
                {"san": self.board.san(move), "uci": move.uci()}
                for move in self.board.legal_moves
            ],
        }


class Store:
    def __init__(self):
        state = Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state")
        self.path = state / "termchess" / "games.sqlite3"
        self.path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
        with self.connect() as db:
            db.execute("""CREATE TABLE IF NOT EXISTS games (
                id TEXT PRIMARY KEY, opponent TEXT NOT NULL, difficulty TEXT NOT NULL,
                revision INTEGER NOT NULL, history TEXT NOT NULL,
                player_side TEXT NOT NULL DEFAULT 'white'
            )""")
            if not self.has_player_side(db):
                db.execute("BEGIN IMMEDIATE")
                if not self.has_player_side(db):
                    db.execute("ALTER TABLE games ADD COLUMN player_side TEXT NOT NULL DEFAULT 'white'")

    @staticmethod
    def has_player_side(db):
        return any(column[1] == "player_side" for column in db.execute("PRAGMA table_info(games)"))

    @contextmanager
    def connect(self):
        db = sqlite3.connect(self.path, timeout=0.3)
        try:
            with db:
                yield db
        finally:
            db.close()

    def new(self, opponent, difficulty=None, *, player_side="white"):
        difficulty = difficulty or ("beginner" if opponent == "engine" else "free")
        self.validate_difficulty(opponent, difficulty)
        with self.connect() as db:
            while True:
                game_id = uuid4().hex[:12]
                inserted = db.execute("""INSERT OR IGNORE INTO games (id, opponent, difficulty, revision, history, player_side)
                    SELECT ?, ?, ?, 0, '[]', ? WHERE NOT EXISTS (SELECT 1 FROM games WHERE id = ?)""",
                    (game_id, opponent, difficulty, player_side, f"g_{game_id}"))
                if inserted.rowcount:
                    return Game(game_id, opponent, difficulty, 0, chess.Board(), [], player_side)

    @staticmethod
    def validate_difficulty(opponent, difficulty):
        if difficulty == "free" and opponent == "engine":
            raise GameError("invalid_difficulty", "Computer games require an engine difficulty.")

    @staticmethod
    def load(db, game_id, after=None):
        game_id = game_id.removeprefix("g_")
        row = db.execute("SELECT * FROM games WHERE id IN (?, ?)", (game_id, f"g_{game_id}")).fetchone()
        if row is None:
            raise GameError("not_found", "Game not found. Check the game ID.")
        if row[3] == after:
            return None
        return Store.from_row(row)

    @staticmethod
    def from_row(row):
        game_id, opponent, difficulty, revision, history, player_side = row
        board, moves = chess.Board(), []
        for uci in json.loads(history):
            move = chess.Move.from_uci(uci)
            moves.append(board.san(move))
            board.push(move)
        return Game(game_id, opponent, difficulty, revision, board, moves, player_side)

    def get(self, game_id, after=None):
        with self.connect() as db:
            return self.load(db, game_id, after)

    def list(self):
        with self.connect() as db:
            rows = db.execute("SELECT * FROM games ORDER BY rowid DESC").fetchall()
        return [self.from_row(row) for row in rows]

    @contextmanager
    def update(self, game_id, expected):
        with self.connect() as db:
            db.execute("BEGIN IMMEDIATE")
            game = self.load(db, game_id)
            if game.revision != expected:
                raise GameError("stale_revision", "Game changed. Read its current state first.")
            yield game
            game.revision += 1
            db.execute("UPDATE games SET difficulty = ?, revision = ?, history = ? WHERE id = ?",
                       (game.difficulty, game.revision,
                        json.dumps([move.uci() for move in game.board.move_stack]), game.stored_id))

    def difficulty(self, game_id, expected, level):
        with self.update(game_id, expected) as game:
            self.validate_difficulty(game.opponent, level)
            game.difficulty = level
        return game

    def move(self, game_id, side, expected, notation, *, engine=False):
        with self.update(game_id, expected) as game:
            board = game.board
            if board.outcome():
                raise GameError("game_over", "This game has ended.")
            if side != game.turn:
                raise GameError("wrong_turn", f"It is {game.turn}'s turn.")
            if engine != game.engine_turn:
                message = f"Only the computer may play {side} in this game." if game.engine_turn else "Not the computer's turn."
                raise GameError("engine_turn", message)
            try:
                move = board.parse_san(notation.strip())
                if not move:
                    raise ValueError("null move")
            except ValueError:
                raise GameError("illegal_move", "Illegal move. Enter SAN or UCI, e.g. Nf3 or g1f3.") from None
            game.moves.append(board.san(move))
            board.push(move)
        return game
