const assert = require('node:assert/strict')
const {source} = require('./economy.cjs')

// Exact marginal odds per required gem, conditional on opening the right crate.
function requirements(text = source) {
  function block(name) {
    const body = text.split('local '+name+' = {')[1]?.split(/\r?\n}/)[0]
    assert(body, 'Check table '+name)
    return body.replace(/--[^\n]*/g,'')
  }
  const tiers = [...block('RARITIES').matchAll(/Name\s*=\s*"([^"]+)"/g)]
    .map(m=>({name:m[1], remaining:1, total:0}))
  const gems = new Map()
  const roster = block('GEMS')
  // Match Studio's effective roster. The later AncientCoin entry replaces the earlier one.
  const entries = [...roster.matchAll(/^\s*(\w+)\s*=\s*\{([^{}]*)\}/gm)]
  const effective = new Map(entries.map(([,id,row])=>[id,row]))
  for (const [id,row] of effective) {
    if (/\bExclusive\s*=\s*true/.test(row)) continue
    const number = k=>Number(row.match(new RegExp('\\b'+k+'\\s*=\\s*([\\d.eE+-]+)\\s*(?:,|$)'))?.[1])
    const tier = tiers[number('Rarity')-1]
    assert(tier,id)
    if (/\bSecret\s*=/.test(row)) {
      const p = number('Chance')
      assert(p>0 && p<1,id)
      tier.remaining *= 1-p
    } else {
      const weight = number('Weight')
      assert(weight>0,id)
      tier.total += weight
      gems.set(id,{tier,weight})
    }
  }
  assert.equal([...roster.matchAll(/\bRarity\s*=/g)].length,
    [...roster.matchAll(/^\s*(\w+)\s*=\s*\{([^{}]*)\}/gm)].length,'Review gem row format')
  const result = []
  for (const [,level,list] of block('PRESTIGE_REQUIREMENTS').matchAll(/\[(\d+)\]\s*=\s*\{([^}]+)}/g)) {
    for (const [,gem] of list.matchAll(/"(\w+)"/g)) {
      assert(gems.has(gem),gem)
      const {tier,weight} = gems.get(gem)
      const p = tier.remaining*weight/tier.total
      const quantile = miss=>Math.ceil(Math.log(miss)/Math.log1p(-p))
      result.push({level:+level,gem,crate:tier.name,p,median:quantile(.5),p90:quantile(.1)})
    }
  }
  return result
}
module.exports = {requirements}
if (require.main===module) {
  console.log('Individual gems, independent base rolls of the named crate. Excludes acquisition, cash, boosts, events, steals and prior inventory.')
  console.table(requirements().map(({p,...row})=>({...row,percent:(100*p).toFixed(3)})))
}
