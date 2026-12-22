const assert = require('node:assert/strict')
const {model,simulate,source}=require('../simulations/economy.cjs')
const {existsSync,readFileSync}=require('node:fs')
const {join}=require('node:path')
let passed=0
function test(label,fn){fn(); console.log('PASS',label); passed++}
const {pool,prestige}=model()
test('gem definitions and models cannot shadow another gem',()=>{
  const {requirements}=require('../simulations/prestige.cjs')
  assert.throws(()=>requirements(source.replace(/\bCollectorCoin\s*=\s*\{/, 'AncientCoin = {')),/Duplicate gem ID: AncientCoin/)
  const models=readFileSync(join(__dirname,'../ServerScriptService/GemModels.luau'),'utf8')
  const ids=[...models.matchAll(/\bMODELS\.(\w+)\s*=/g)].map(m=>m[1])
  assert.equal(new Set(ids).size,ids.length,'Duplicate gem model ID')
  assert(ids.includes('AncientCoin') && ids.includes('CollectorCoin'))
})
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
const fs = require('node:fs')
const manifest = require('./scripts.json')
const root = join(__dirname,'..')
test('synced script inventory matches the Studio baseline',()=>{
  const files = ['ReplicatedStorage','ServerScriptService','StarterPlayerScripts'].flatMap(dir=>
    fs.readdirSync(join(root,dir),{recursive:true})
      .filter(f=>f.endsWith('.luau')).map(f=>dir+'/'+f.replaceAll('\\','/')))
  assert.deepEqual(files.sort(),manifest)
  for(const file of manifest) assert(fs.readFileSync(join(root,file),'utf8').trim(),file)
})
test('direct module imports resolve in the synced tree',()=>{
  const paths = new Set(manifest)
  for(const file of manifest) {
    if(file.includes('/OLD_')) continue
    const base=file.endsWith('/init.local.luau') ? file.split('/').slice(0,-1).join('/') : file.replace(/\.(local\.|legacy\.)?luau$/,'')
    const src=fs.readFileSync(join(root,file),'utf8').replace(/--[^\n]*/g,'')
    for(const [,arg] of src.matchAll(/\brequire\s*\(\s*([^)]+)/g)){
      const match=arg.trim().match(/^(?:game\.)?(ReplicatedStorage|ServerScriptService|script(?:\.Parent)?)(?:\.(\w+)|:WaitForChild\(["'](\w+)["'])$/)
      assert(match,file+' review import '+arg)
      const dir=match[1]==='script' ? base : match[1]==='script.Parent' ? base.slice(0,base.lastIndexOf('/')) : match[1]
      const target=dir+'/'+(match[2]||match[3])+'.luau'
      assert(paths.has(target),file+' missing '+target)
    }
  }
})
test('prestige requirements and exact base-roll percentiles',()=>{
  const rows=require('../simulations/prestige.cjs').requirements()
  assert.deepEqual(prestige.map((_,i)=>rows.filter(r=>r.level===i+1).length),[1,2,2,2,2,2,2,2,2,2])
  assert.equal(rows[0].gem,'IronOre')
  assert.equal(rows[0].p,(1-.0001)*.15)
  const mask=rows.find(r=>r.gem==='PharaohsMask')
  assert.deepEqual([mask.level,mask.crate,mask.median,mask.p90],[9,'Ancient',46,153])
  for(const {p,median,p90} of rows){
    for(const [n,target] of [[median,.5],[p90,.9]]){
      assert(1-(1-p)**n>=target && 1-(1-p)**(n-1)<target)
    }
  }
})
console.log(passed,'local checks passed. Studio execution and product ownership untested.')
