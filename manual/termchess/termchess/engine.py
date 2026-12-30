import asyncio
import os
import shutil
from contextlib import suppress

from chess import engine

from .game import GameError

SETTINGS = {"beginner": (0, 0.12), "normal": (8, 0.25), "challenge": (20, 0.6)}


def engine_path():
    path = shutil.which(os.environ.get("TERMCHESS_STOCKFISH", "stockfish"))
    if not path:
        raise GameError("missing_engine", "Stockfish not found. Install it or set TERMCHESS_STOCKFISH.")
    return path


async def suggest(game):
    if game.difficulty == "free":
        raise GameError("free_play", "Free play has no engine suggestion. Pick a difficulty first.")
    if game.board.outcome():
        raise GameError("game_over", "This game has ended.")
    skill, time = SETTINGS[game.difficulty]
    transport = None
    try:
        async with asyncio.timeout(5):
            transport, protocol = await engine.popen_uci(engine_path())
            result = await protocol.play(game.board, engine.Limit(time=time),
                                         options={"Skill Level": skill})
            if result.move not in game.board.legal_moves:
                raise engine.EngineError("No legal move returned.")
            return result.move
    except (OSError, TimeoutError, engine.EngineError) as error:
        raise GameError("engine_failed", f"Stockfish could not respond: {error or 'timed out'}") from error
    finally:
        if transport is not None:
            try:
                with suppress(TimeoutError, engine.EngineError):
                    await asyncio.wait_for(protocol.quit(), 0.25)
            finally:
                transport.close()
