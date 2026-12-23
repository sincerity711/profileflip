// Generate only the logos used by My Profiles. The installed app never fetches icons or sends account names.
const fs = require('node:fs')
const {Resvg} = require('@resvg/resvg-js')
const set = require('@iconify-json/logos/icons.json')
const out = 'Resources/Logos'
fs.mkdirSync(out, {recursive:true})
function render(name, key, width, transform = s => s) {
  const icon = set.icons[key]
  if (!icon) throw Error('Missing logo ' + key)
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${icon.width||set.width} ${icon.height||set.height}">${transform(icon.body)}</svg>`
  const image = new Resvg(svg, {fitTo:{mode:'width',value:width}}).render()
  fs.writeFileSync(`${out}/${name}.png`, image.asPng())
}
const logos = {perplexity:'perplexity-icon',x:'x',google:'google-icon',chatgpt:'openai-icon',claude:'claude-icon',github:'github-icon',
  gmail:'google-gmail-2020',microsoft:'microsoft-icon',apple:'apple',figma:'figma',notion:'notion-icon',
  discord:'discord-icon',slack:'slack-icon',linkedin:'linkedin-icon',youtube:'youtube-icon',facebook:'facebook'}
for (const [name,key] of Object.entries(logos)) render(name,key,96)
// Render Douyin icon on a dark rounded square with white core so it stays legible in both light and dark modes.
{
  const icon = set.icons['tiktok-icon']
  if (!icon) throw Error('Missing logo tiktok-icon')
  const whiteCore = icon.body.replace('<path d="M175.803', '<path fill="#ffffff" d="M175.803')
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 360 360"><rect width="360" height="360" rx="84" fill="#161823"/><g transform="translate(52 35)">${whiteCore}</g></svg>`
  fs.writeFileSync(`${out}/douyin.png`, new Resvg(svg, {fitTo:{mode:'width',value:96}}).render().asPng())
}
render('chrome','chrome',896)
render('edge','microsoft-edge',896)
// Retain Chrome's geometry and white ring. Tint the blades and replace the blue hub with the profile color.
const palette = ['317af2','e84447','13a472','ed990a','8654ef','e34d97','007f9d']
function mix(from,to,amount) {
  return [0,2,4].map(i=>Math.round(parseInt(from.slice(i,i+2),16)*(1-amount)+parseInt(to.slice(i,i+2),16)*amount).toString(16).padStart(2,'0')).join('')
}
palette.forEach((tint,i)=>render('chrome-'+i,'chrome',896,body=>{
  if(!body.includes('#1a73e8')) throw Error('Review Chrome artwork before regenerating')
  return body.replace(/#([a-f0-9]{6})\b/ig,(_,hex)=>'#'+(hex==='1a73e8'?tint:mix(hex,tint,i===0?0:0.32)))
}))
palette.forEach((tint,i)=>render('edge-'+i,'microsoft-edge',896,body=>{
  if(!body.includes('#0078d4')) throw Error('Review Edge artwork before regenerating')
  return body.replace(/#([a-f0-9]{6})\b/ig,(_,hex)=>'#'+mix(hex,tint,i===0?0:0.42))
}))
