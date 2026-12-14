// Read the synced server source without executing it or contacting Roblox.
const fs = require('node:fs')
const path = require('node:path')
const assert = require('node:assert/strict')
const source = fs.readFileSync(path.join(__dirname,'../ServerScriptService/GemTycoonMain.legacy.luau'),'utf8')
function model(text = source) {
  function extract(re) {
    const value = text.match(re)?.[1]
    assert(value, 'Review source format for ' + re)
    return value
  }
  const base = Number(extract(/local PRESTIGE_BASE_COST\s*=\s*(\d+)\s/))
  const growth = Number(extract(/local PRESTIGE_COST_MULT\s*=\s*(\d+)\s/))
  assert(text.includes('return PRESTIGE_BASE_COST * PRESTIGE_COST_MULT ^ level'))
  const mult = extract(/local PRESTIGE_MULTS\s*=\s*{\s*\[0\]\s*=\s*([^}]+)}/).split(',').map(Number)
  const rows = extract(/local RARITIES\s*=\s*\{([\s\S]*?)\r?\n\}/).split('\n')
  const tiers = []
  for (const row of rows) {
    if (!row.trim().startsWith('{')) continue
    const name = row.match(/Name\s*=\s*"([^"]+)"/)?.[1]
    const weight = Number(row.match(/Weight\s*=\s*([\d.]+)\s*,/)?.[1])
    assert(name && Number.isFinite(weight), 'Check RARITIES row')
    if (!/\b(Event|Merchant)\s*=/.test(row)) tiers.push({name,weight})
  }
  const rates = extract(/SNOW\.WorldPool=\{\}[\s\S]*?local rates=\{([^}]+)\}/).split(',').map(Number)
  const share = Number(extract(/chance=([\d.]+)\*priorWeight\(id\)\/total/))
  assert.equal(rates.length,3)
  const rare = tiers.splice(-3)
  const total = tiers.reduce((a,t)=>a+t.weight,0)
  assert(tiers.every(t=>t.weight>0) && total>0,'Review fallback weights')
  const pool = [...rare.map(({name},i)=>({name,p:rates[i]})),
    ...tiers.map(({name,weight})=>({name,p:share*weight/total}))]
  assert(pool.every(t=>t.p>0) && Math.abs(pool.reduce((a,t)=>a+t.p,0)-1)<1e-10)
  const prestige = mult.slice(1).map((income,i)=>({level:i+1,cash:base*growth**i,income}))
  return {pool,prestige}
}
function simulate(pool,n,seed) {
  assert(Number.isSafeInteger(n) && n>0 && n<=1e8,'Use 1 to 100000000 draws')
  assert(Number.isInteger(seed) && seed>=0 && seed<=0xffffffff,'Use a uint32 seed')
  const counts = pool.map(()=>0)
  let state=seed
  for(let i=0;i<n;i++) {
    // Mulberry32 for repeatable samples, independent of Studio RNG.
    let x=state=(state+0x6D2B79F5)>>>0
    x=Math.imul(x^x>>>15,x|1)
    x^=x+Math.imul(x^x>>>7,x|61)
    let u=((x^x>>>14)>>>0)/4294967296
    let j=0
    while(j<pool.length-1 && (u-=pool[j].p)>=0) j++
    counts[j]++
  }
  return pool.map(({name,p},i)=>({name,count:counts[i],expected:n*p,
    expectedSD:Math.sqrt(n*p*(1-p)),probability:p}))
}
module.exports={model,simulate,source}
if(require.main===module) {
  const {pool,prestige}=model()
  const n=Number(process.argv[2]??100000), seed=Number(process.argv[3]??20261214)
  console.log('Base rolls only. Excludes pity, events, dig-site replacement and player actions.')
  console.log({n,seed})
  console.table(simulate(pool,n,seed))
  console.log('Cash to enter each prestige and ordinary gem income multiplier')
  console.table(prestige)
}
