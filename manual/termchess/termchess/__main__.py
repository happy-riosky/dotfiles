import argparse
import asyncio
import json
import sqlite3
import sys

from .engine import engine_path, suggest
from .game import LEVELS, GameError, Store


def main():
    parser = argparse.ArgumentParser(prog="termchess", description="Play terminal chess.")
    commands = parser.add_subparsers(dest="command", required=True)
    levels = (*LEVELS, "free")
    new = commands.add_parser("new", help="create a game and print its ID in JSON")
    new.add_argument("--opponent", choices=("engine", "agent"), default="engine")
    new.add_argument("--difficulty", choices=levels)
    new.add_argument("--side", choices=("white", "black"), default="white", help="your side")
    saved = commands.add_parser("list", help="list saved games, newest created first")
    saved.add_argument("--json", action="store_true", help="emit JSON instead of a human summary")
    tui = commands.add_parser("tui", help="play a new or saved game")
    target = tui.add_mutually_exclusive_group()
    target.add_argument("--game")
    target.add_argument("--resume", action="store_true", help="choose a saved game interactively")
    target.add_argument("--opponent", choices=("engine", "agent"))
    tui.add_argument("--difficulty", choices=levels, help="starting difficulty for a new game")
    tui.add_argument("--side", choices=("white", "black"), help="your side in a new game (default: white)")
    tui.add_argument("--unicode", action="store_true", help="use standard chess glyphs instead of Nerd Font")
    status = commands.add_parser("status", help="read the game and all legal moves")
    status.add_argument("--json", action="store_true", help="emit JSON instead of a human summary")
    move = commands.add_parser("move", help="submit a SAN or UCI move")
    move.add_argument("--side", choices=("white", "black"), required=True)
    move.add_argument("notation")
    difficulty = commands.add_parser("difficulty", help="change a game's difficulty")
    difficulty.add_argument("level", choices=levels)
    hint = commands.add_parser("suggest", help="ask Stockfish for one move without playing it")
    for command in (status, move, difficulty, hint):
        command.add_argument("--game", required=True)
    for command in (move, difficulty):
        command.add_argument("--expect-revision", type=int, required=True)
    args = parser.parse_args()
    if args.command == "tui" and (args.game or args.resume) and args.difficulty:
        tui.error("--difficulty is only for new games; press d for a saved game")
    if args.command == "tui" and (args.game or args.resume) and args.side:
        tui.error("--side is only for new games")

    try:
        store = Store()
        if args.command == "new":
            result = {"game": store.new(args.opponent, args.difficulty, player_side=args.side).id}
        elif args.command == "list":
            result = [game.summary() for game in store.list()]
            if not args.json:
                for summary in result:
                    state = summary["result"] or f"{summary['turn'].title()} to move"
                    print(f"{summary['game']} · {summary['opponent']}/{summary['difficulty']}"
                          f" · You: {summary['player_side']} · {state} · Last: {summary['last_move'] or '—'}")
                if not result:
                    print("No saved games.")
                return 0
        elif args.command == "tui":
            from .tui import ChessApp, ResumeApp

            if args.game:
                game = store.get(args.game)
            elif args.resume:
                games = store.list()
                if not games:
                    print("No saved games.")
                    return 0
                game_id = ResumeApp(games).run()
                if game_id is None:
                    return 0
                game = store.get(game_id)
            else:
                opponent = args.opponent or "engine"
                if opponent == "engine":
                    engine_path()
                game = store.new(opponent, args.difficulty, player_side=args.side or "white")
            ChessApp(store, game, unicode=args.unicode).run()
            font_option = " --unicode" if args.unicode else ""
            print(f"Resume: termchess tui --game {game.id}{font_option}")
            return 0
        elif args.command == "move":
            result = store.move(args.game, args.side, args.expect_revision, args.notation).snapshot()
        elif args.command == "difficulty":
            result = store.difficulty(args.game, args.expect_revision, args.level).snapshot()
        else:
            game = store.get(args.game)
            if args.command == "suggest":
                choice = asyncio.run(suggest(game))
                result = {"game": game.id, "revision": game.revision,
                          "san": game.board.san(choice), "uci": choice.uci()}
            elif args.json:
                result = game.snapshot()
            else:
                print(game.board.unicode(borders=True))
                print(f"{game.id} · {game.opponent}/{game.difficulty} · revision {game.revision}")
                print(game.board.result() if game.board.outcome() else f"{game.turn.title()} to move")
                return 0
        print(json.dumps(result))
        return 0
    except (GameError, OSError, sqlite3.Error) as error:
        print(json.dumps({"error": getattr(error, "code", "storage_failed"), "message": str(error)}),
              file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
