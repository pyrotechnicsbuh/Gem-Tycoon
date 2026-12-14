const assert = require('node:assert/strict')
const {model,simulate,source}=require('../simulations/economy.cjs')
const {existsSync}=require('node:fs')
const {join}=require('node:path')
let passed=0
function test(label,fn){fn(); console.log('PASS',label); passed++}
const {pool,prestige}=model()
test('ordinary crate roster and top three rates',()=>{
  assert.deepEqual(pool.map(t=>t.name),['Celestial','Ancient','Divine','Common','Uncommon','Rare','Epic','Legendary','Mythic'])
  assert.deepEqual(pool.slice(0,3).map(t=>t.p),[.003,.0008,.00015])
  assert(Math.abs(pool[3].p-.498025)<1e-10)
})
test('invalid probability mass rejected',()=>assert.throws(()=>model(source.replace('.99605*priorWeight','.8*priorWeight'))))
test('seeded rolls repeat and conserve counts',()=>{
  const results=simulate(pool,100000,20261214)
  assert.deepEqual(results,simulate(pool,100000,20261214))
  assert.equal(results.reduce((n,r)=>n+r.count,0),100000)
  assert(results.every(r=>Math.abs(r.count-r.expected)<6*r.expectedSD))
})
test('invalid draw count rejected',()=>assert.throws(()=>simulate(pool,-1,1)))
test('prestige entry costs and multipliers',()=>{
  assert.equal(prestige.length,10)
  assert.deepEqual(prestige[0],{level:1,cash:500000,income:1.5})
  assert.deepEqual(prestige[9],{level:10,cash:5038848000000,income:50})
  assert(prestige.every((r,i)=>!i || (r.cash===6*prestige[i-1].cash && r.income>prestige[i-1].income)))
})
test('server modules available on disk',()=>{
  for(const name of ['GemModels','CollectorService','CollectorStall','AdminGiftMailbox'])
    assert(existsSync(join(__dirname,'../ServerScriptService',name+'.luau')),name)
})
test('single main receipt callback and distinct pass/gift IDs',()=>{
  assert.equal(source.match(/MarketplaceService\.ProcessReceipt\s*=/g)?.length,1)
  const block=source.match(/local GAMEPASSES = \{([\s\S]*?)\r?\n\}/)[1]
  const ids=[...block.matchAll(/\b(?:Id|GiftProductId)\s*=\s*(\d+)/g)].map(m=>Number(m[1]))
  for(const key of ['VIP_GAMEPASS_ID','VIP_GIFT_PRODUCT_ID'])
    ids.push(Number(source.match(new RegExp('local '+key+' = (\\d+)'))[1]))
  assert.equal(ids.length,14)
  assert(ids.every(x=>x>0))
  assert.equal(new Set(ids).size,ids.length)
})
console.log(passed,'local checks passed. Studio execution and product ownership untested.')
