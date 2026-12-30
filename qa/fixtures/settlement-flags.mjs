// Accept either default. Each variant is a fresh in-memory string.
// Match exactly one assignment for each flag and verify the resulting mode.
import {strict as assert} from 'node:assert'
export function settlementFlags(source, region, arena = region) {
    for (const [prefix, key, value] of [
        ['enabled=', 'outlands', region],
        ['arena={enabled=', 'outlandsArena', arena],
    ]) {
        const token = state => prefix + state + ',id="' + key + '"'
        const off = token(false), on = token(true)
        assert.equal(source.split(off).length + source.split(on).length, 3, 'Missing or repeated '+key)
        const target = token(value)
        source = source.replace(source.includes(off) ? off : on, target)
        assert.equal(source.split(target).length, 2)
        assert(!source.includes(token(!value)))
    }
    return source
}
