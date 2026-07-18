package perplexica.protocol;

import perplexica.protocol.Wire;

/**
 * Why a patch could not be applied.
 *
 * These are the cases where silently doing nothing would hide a real
 * divergence: a patch aimed at a block we never saw, a pointer we do not
 * model, or a pointer aimed at the wrong kind of block. Tolerance at the
 * *decode* boundary keeps the stream alive; strictness here keeps a
 * mis-shaped patch from being mistaken for a successful update.
 */
enum PatchError {
    /** No block with this id has been added yet — patch arrived before its `block` event. */
    NoSuchBlock(blockId:String);

    /** A pointer or op outside the modelled subset, carried verbatim for diagnosis. */
    UnsupportedPointer(op:String, path:String);

    /** A modelled pointer aimed at a block that has no such field (`/subSteps` on a text block). */
    PointerTypeMismatch(path:String, blockKind:String);
}

/** Either a successfully patched value or the reason it was rejected. */
enum Outcome<T> {
    Patched(value:T);
    Rejected(error:PatchError);
}

/**
 * Applies the modelled RFC-6902 subset to a block list.
 *
 * Every op is a whole-value replace (see `Wire.PatchOp`), so application is
 * naturally idempotent: replaying the same patch yields an identical list.
 * That is what lets the store dedupe on `(block_id, path)` with last-write-wins
 * rather than tracking sequence numbers — a reconnect that replays events
 * cannot corrupt state by double-applying them.
 *
 * Blocks are treated as immutable: a new list is returned and the input is
 * never mutated.
 */
class Patch {
    /**
     * Applies `ops` in order to the block `blockId` names. Rejects wholesale on
     * the first bad op rather than applying a prefix — a partially applied
     * patch is a state no backend event describes.
     */
    public static function apply(blocks:Array<Block>, blockId:String, ops:Array<PatchOp>):Outcome<Array<Block>> {
        final index = indexOf(blocks, blockId);
        if (index == -1) return Rejected(NoSuchBlock(blockId));

        var block = blocks[index];
        for (op in ops) {
            switch applyOne(block, op) {
                case Patched(patched): block = patched;
                case Rejected(error): return Rejected(error);
            }
        }

        final out = blocks.copy();
        out[index] = block;
        return Patched(out);
    }

    /** Single-op application against one block. Exposed for focused tests. */
    public static function applyOne(block:Block, op:PatchOp):Outcome<Block> {
        return switch [op, block] {
            case [ReplaceSubSteps(subSteps), Research(id, _)]:
                Patched(Research(id, subSteps));

            case [ReplaceText(text), Text(id, _)]:
                Patched(Text(id, text));

            case [UnsupportedOp(rawOp, path), _]:
                Rejected(UnsupportedPointer(rawOp, path));

            case [ReplaceSubSteps(_), other]:
                Rejected(PointerTypeMismatch("/subSteps", kindOf(other)));

            case [ReplaceText(_), other]:
                Rejected(PointerTypeMismatch("/data", kindOf(other)));
        }
    }

    static function indexOf(blocks:Array<Block>, blockId:String):Int {
        for (i => block in blocks) if (idOf(block) == blockId) return i;
        return -1;
    }

    /** The server-assigned uuid every block variant carries. */
    public static function idOf(block:Block):String {
        return switch block {
            case Research(id, _) | Sources(id, _) | Text(id, _)
               | Suggestions(id, _) | UnknownBlock(id, _): id;
        }
    }

    /** The wire's `type` string, for error messages that name what was actually there. */
    static function kindOf(block:Block):String {
        return switch block {
            case Research(_, _): "research";
            case Sources(_, _): "source";
            case Text(_, _): "text";
            case Suggestions(_, _): "suggestion";
            case UnknownBlock(_, kind): kind;
        }
    }
}
