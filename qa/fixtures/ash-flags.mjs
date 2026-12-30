// Only rewrite the two exact Atlas flags, in memory, without changing Settlement.
import {strict as assert} from 'node:assert'
export function ashFlags(source, region, arena = region) {
    for (const [prefix, key, value] of [
        ['enabled=', 'cinderReach', region],
        ['arena={enabled=', 'cinderContest', arena],
    ]) {
        assert.equal(typeof value,'boolean')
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
