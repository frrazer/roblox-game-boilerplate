// Original menu illustrations. Run with Node and sharp 0.35 (no network or font inputs).
// Each shape is a hand-drawn SVG path. Render a second ink pass below the painted
// layers so the outside contour stays constant even on scaled stacks and pairs.
const fs = require('node:fs')
const path = require('node:path')
const sharp = require('sharp')
const output = file => path.join(__dirname, file)
const palettes = {
  y: 'ffc91f f08c00 fff07a', r: 'f5333f b3153a ff7a6b',
  b: '2f8bff 1450d2 7cc8ff', g: '3fd42a 1b9a2c b4ff5e',
  p: 'a53cf0 6a1cb8 dd94ff', t: 'b5622d 7a3a1e e39550',
  s: '8fa3c8 56678f dfe9ff', w: 'ffffff c6d4ee ffffff',
}
const colors = { k: '#0b0d1c', none: 'none' }
for (const [key, values] of Object.entries(palettes)) {
  const [mid,dark,light] = values.split(' ')
  colors[key] = '#' + mid
  colors[key+'d'] = '#' + dark
  colors[key+'l'] = '#' + light
}
let brush, ink, scale, serial, zoom
function paint(d,c,stroke='none',weight=0) {
  if (!colors[c] || !colors[stroke]) throw Error('Missing palette colour')
  return '<path d="'+d+'" fill="'+colors[c]+'" stroke="'+colors[stroke]+'" stroke-width="'+weight+'"/>'
}
const fill = (d,c) => { brush += paint(d,c) }
const edge = (d,c='k',width=8) => { brush += paint(d,'none',c,width/(scale*zoom)) }
function clip(d,fn) {
  const id = 'c'+(++serial)
  brush += '<clipPath id="'+id+'"><path d="'+d+'"/></clipPath><g clip-path="url(#'+id+')">'
  fn()
  brush += '</g>'
}
function body(d,c,shadow='',light='',line=8) {
  ink += paint(d,'k','k',23/(scale*zoom))
  fill(d,c)
  if (shadow || light) clip(d,()=>{
    if (shadow) fill(shadow,c+'d')
    if (light) fill(light,c+'l')
  })
  if (line) edge(d,'k',line)
}
function group(t,fn,factor=1) {
  const tag='<g transform="'+t+'">'
  ink += tag
  brush += tag
  const old=scale
  scale*=factor
  fn()
  scale=old
  ink += '</g>'
  brush += '</g>'
}
function place(x,y,s,angle,fn) {
  group('translate('+x+' '+y+') rotate('+angle+') scale('+s+') translate(-250 -250)',fn,s)
}
const tilt=(angle,fn)=>place(250,250,1,angle,fn)
function oval(x,y,rx,ry=rx) {
  return 'M'+(x-rx)+' '+y+'a'+rx+' '+ry+' 0 1 1 '+(rx*2)+' 0a'+rx+' '+ry+' 0 1 1 '+(-rx*2)+' 0Z'
}
function box(x,y,w,h,r) {
  return 'M'+(x+r)+' '+y+'h'+(w-r*2)+'q'+r+' 0 '+r+' '+r+'v'+(h-r*2)+'q0 '+r+' '+(-r)+' '+r+'h'+(r*2-w)+'q'+(-r)+' 0 '+(-r)+' '+(-r)+'v'+(r*2-h)+'q0 '+(-r)+' '+r+' '+(-r)+'Z'
}
function poly(points,r=0) {
  if(!r) return 'M'+points.join(' ')+'Z'
  const result = []
  const n=points.length
  for(let i=0;i<n;i++) {
    const [x,y]=points[i]
    const toward=([a,b])=>{
      const t=Math.min(.48,r/Math.hypot(a-x,b-y))
      return [x+t*(a-x),y+t*(b-y)]
    }
    result.push((i?'L':'M')+toward(points[(i+n-1)%n])+'Q'+[x,y]+' '+toward(points[(i+1)%n]))
  }
  return result.join('')+'Z'
}
const icons=[]
function icon(name,purpose,draw,notes='') {
  icons.push({name,purpose,draw,notes})
}

// Currency. A chisel-cut star is shared by the token and the stacked coins.
const stamp = poly([[231,107],[261,107],[298,188],[389,201],[397,230],[330,294],
                    [343,383],[318,398],[246,356],[167,398],[144,382],[160,293],
                    [94,227],[104,201],[193,188]],6)
function starDie(x,y,s,angle) {
  place(x,y,s,angle,()=>{
    group('translate(0 13)',()=>fill(stamp,'yd'))
    fill(stamp,'yl')
    edge(stamp,'yd',8)
  })
}
function coin() {
  const rim='M228 32L278 32C391 32 467 137 467 250C467 375 386 468 278 468L228 468Z'
  body(rim,'yd')
  fill('M327 47Q412 78 444 162L377 162Z','y')
  fill('M387 203L458 203Q462 216 462 233L391 233Z','y')
  edge(rim)
  const face=oval(220,250,187,218)
  body(face,'y','M77 422Q340 399 386 134L454 293L327 496H100Z',
       'M10 223C52 130 140 70 269 58L177 0L17 78Z')
  const inset=oval(220,250,147,172)
  fill(inset,'yd')
  clip(inset,()=>fill(oval(225,271,148,171),'y'))
  group('translate(220 244) scale(.83 1) translate(-250 -250)',()=>starDie(250,250,.89,0))
}
icon('coin','Currency and prices',()=>tilt(19,coin))
icon('coins_pair','Double coin reward',()=>{
  place(175,188,.72,-17,coin)
  place(320,312,.74,19,coin)
})
function disk(cx,cy,top) {
  group('translate('+cx+' '+cy+')',()=>{
    const wall='M-185 0H185V57C185 106 91 135 0 135C-99 135 -185 105 -185 57Z'
    body(wall,'yd')
    clip(wall,()=>{
      fill('M-174 0H-51V136H-174Z','y')
      fill('M-144 0H-116V136H-144Z','yl')
      fill('M118 0H145V136H118Z','y')
    })
    edge(wall)
    body(oval(0,0,185,76),'y','','M-209 45Q-171 -63 65 -61L21 -113H-176Z',top?7:5)
    if(top) group('scale(1 .425)',()=>{
      fill(oval(0,0,140,132),'yd')
      fill(oval(0,12,135,121),'y')
      starDie(0,-2,.78,-8)
    })
  })
}
function stack(n) {
  const offsets=[0,-14,8,-6,9,-3]
  for(let i=0;i<n;i++) disk(250+offsets[i],340-i*81,i===n-1)
}
icon('coins_small','Small currency pack',()=>tilt(-5,()=>stack(4)))
icon('coins_medium','Medium currency pack',()=>{
  place(258,202,.585,-2,()=>stack(5))
  place(149,310,.594,-6,()=>stack(3))
  place(353,342,.597,4,()=>stack(2))
})
icon('coins_bag','Large currency pack',()=>tilt(-7,()=>{
  body('M89 123Q244 30 411 118L391 244H110Z','td')
  place(167,142,.45,-33,coin)
  place(319,125,.53,23,coin)
  place(235,185,.46,-9,coin)
  body('M140 183L358 183C393 237 459 289 458 375Q456 450 381 462Q259 490 109 461C46 448 30 403 47 344C61 286 111 239 140 183Z','t',
       'M66 421C162 436 356 410 359 302L322 232L372 212L510 331V510H87Z M105 244L200 204L145 303L169 234Z',
       'M65 368Q71 304 139 260L106 347Z')
  body('M91 125Q137 139 181 163Q261 177 331 151L400 114Q428 114 420 146L388 203Q267 259 123 206L78 155Q61 124 91 125Z','t',
       'M68 142Q235 215 435 131L394 236H122Z',
       'M89 111L231 137L200 177L121 161Z')
  body('M130 199Q245 238 373 198Q399 192 394 222Q392 240 370 246Q256 280 131 246Q106 239 106 216Q106 191 130 199Z','r',
       'M328 196L293 273H404V184Z','M105 202L211 218L183 239L103 218Z')
  place(373,410,.41,30,coin)
}))


// Rewards and navigation
function keyhole(x,y,s) {
  place(x,y,s,0,()=>fill('M228 236A40 40 0 1 1 272 236L287 304Q289 314 279 314H221Q211 314 213 304Z','k'))
}
icon('chest','Closed reward chest',()=>tilt(-5,()=>{
  // The barrel lid and the strongbox share the same vanishing edges.
  body('M42 215L450 190L450 380Q450 395 436 401L359 435Q351 438 332 436L63 405Q45 403 45 383Z','b',
       'M32 217H462V439L335 448L327 268L30 245Z M32 361L332 392V440L30 418Z',
       'M40 232L210 243L73 372H40Z')
  body('M44 213L45 383Q45 403 63 405L111 411L104 214Z','y',
       'M22 351L145 364V424H30Z','M45 213L117 221L105 268H51Z')
  body('M273 231L278 430L329 436L352 431V235Z','y',
       'M324 234H389V468H243V382L324 391Z','M270 231L331 238L276 291Z')
  body('M37 217L34 151C34 97 70 58 122 56L363 48C428 45 462 89 462 155L463 210Q463 220 450 224L345 250L48 230Q37 230 37 217Z','b',
       'M247 49Q341 71 338 178L339 265L482 214V28Z',
       'M28 144L318 139Q306 69 230 58H74Z')
  fill('M190 61L242 60L161 210L115 206Z','bl')
  body('M36 211L34 151C34 98 72 57 118 56L176 54C124 63 94 102 96 159L99 222L37 220Z','y',
       'M27 180L110 185V237H22Z','M23 130H100L177 38H64Z')
  body('M273 232L270 161Q266 72 193 54L270 51C320 56 342 99 343 160L344 246Z','y',
       'M248 188L324 192L331 100L366 114V264H262Z','M188 68L233 45L301 48L342 122H256Z')
  body('M35 198L338 214L459 185Q469 184 469 200V222Q469 235 459 238L344 268L39 245Q28 244 28 233V211Q28 198 35 198Z','s',
       'M339 180H483V267H339Z','M27 190L348 202L334 229L22 211Z')
  body('M140 183L233 187Q247 187 247 204V279L223 308L149 302L127 276V201Q127 183 140 183Z','y',
       'M249 216L202 284L131 280L154 316H259Z','M118 180H238L198 214L119 212Z')
  keyhole(187,247,.64)
}))
icon('gift','Wrapped present and daily reward',()=>tilt(7,()=>{
  body('M63 198L432 176L424 397Q423 414 411 418L306 463Q296 468 281 465L84 433Q67 430 67 411Z','g',
       'M41 183L469 171L443 434L285 486L297 290L50 257Z',
       'M61 253L191 275L63 379Z')
  body('M141 249L215 257L213 454L139 443Z','r','M130 246H218V309L135 296Z')
  body('M346 261L407 234L400 423L340 448Z','rd')
  body('M38 169Q38 156 53 150L190 106L452 139Q463 140 462 155L455 215Q454 227 440 232L299 281L51 250Q40 248 40 233Z','g',
       'M298 187L472 142L461 246L293 296Z','M22 152L176 91L493 128L299 206L26 174Z')
  edge('M41 172L300 204L454 154M300 204L297 278')
  body('M127 260L126 180L274 118L350 127L209 193L207 270Z','r',
       'M116 241L214 250L213 284H119Z','M117 189L215 200L339 118H191Z')
  body('M345 264L350 190L105 134L163 112L418 165L413 241Z','r',
       'M347 189L429 163L423 250L331 277Z','M87 128L126 114L344 164L326 181Z')
  // Folded bow
  body('M231 146Q118 161 89 111Q69 75 110 36Q130 16 168 39Q211 60 231 115Q283 11 338 28Q374 40 378 85Q382 129 262 148Z','r',
       'M101 104Q123 60 216 135L245 139Q325 58 365 86Q333 165 130 163Z',
       'M82 89L96 26L163 22L190 61Q135 38 82 89Z M253 100Q328 14 375 73L346 12H284Z')
  body(box(194,92,86,74,25),'r','M190 153Q240 146 258 94L290 116V177H191Z','M195 82H248L217 120H190Z')
}))
icon('cart','Shop and market',()=>tilt(-4,()=>{
  body(box(68,155,364,264,16),'bd')
  body(box(93,187,309,168,4),'b','M73 174L419 176L404 261L95 253Z',
       'M88 346L186 248L259 252L139 355Z')
  body('M63 320L437 320L426 442Q425 459 403 459H90Q71 459 70 440Z','t',
       'M64 315H459V471H372L392 366H60Z','M69 356H211L114 448H65Z')
  body(box(42,306,416,51,14),'y','M22 344H486V361H34Z','M21 301H211L176 326H28Z')
  const awning='M29 172L83 67Q91 52 106 52H394Q411 52 417 67L471 172V198Q471 237 427 237Q396 237 382 207Q375 237 338 237Q307 237 294 207Q284 237 250 237Q217 237 206 207Q195 237 162 237Q128 237 118 207Q104 237 73 237Q29 237 29 198Z'
  body(awning,'r','M18 185H494V269H14Z','M28 79L57 29H448L460 79Z')
  clip(awning,()=>{
    for(const d of ['M118 171L154 49H218L206 172V250H118Z','M294 171L282 49H346L382 171V250H294Z']) {
      fill(d,'w')
      clip(d,()=>fill('M15 185H490V255H20Z','wd'))
    }
  })
  edge(awning)
}))
icon('backpack','Inventory and owned items',()=>tilt(8,()=>{
  body('M154 114V77Q154 18 215 18H269Q318 18 324 70L328 115H277L271 75Q270 62 256 62H222Q203 62 202 78V114Z','sd')
  body(box(347,269,130,176,49),'r','M361 379Q461 367 464 290L490 342V460H365Z')
  body('M64 211C71 99 141 69 255 74C346 74 412 121 412 233L410 404Q406 476 325 476L128 467Q54 461 54 399Z','r',
       'M264 63Q379 102 341 297L330 394Q323 450 79 423L75 478L430 496V65Z',
       'M48 234L114 150L98 413L46 395Z')
  body('M57 183Q65 66 207 72Q357 70 355 185Q351 247 303 257L121 252Q55 248 57 183Z','r',
       'M54 209Q262 234 332 121L374 189L349 286L69 262Z',
       'M59 164Q90 116 240 109L274 72L103 64Z')
  body('M92 276L287 282Q340 283 337 336L332 394Q331 441 286 440L101 431Q54 430 55 384L57 325Q59 276 92 276Z','b',
       'M44 393Q320 427 310 280L360 286V457H42Z','M50 357L97 312L259 316L292 277H48Z')
  body('M171 215L242 217L238 273Q236 300 214 300L188 299Q166 299 168 277Z','y',
       'M153 276L255 278L243 309H151Z')
  fill(box(182,238,44,16,6),'k')
}))
const tick='M29 246Q14 231 32 213L92 155Q105 143 122 158L200 232L386 46Q400 32 417 46L480 106Q493 119 480 134L215 412Q202 426 188 412Z'
icon('calendar','Daily rewards calendar',()=>tilt(-8,()=>{
  body(box(54,84,405,375,49),'s','M51 404L458 176L488 473H42Z')
  body(box(41,70,405,364,47),'w','M31 117H468V204H30Z M16 415Q333 421 450 270L458 445H26Z')
  body('M40 180V109Q40 62 87 62H399Q446 62 446 109V180Z','r',
       'M25 155L464 142V206H28Z','M40 47H355L310 89H84L37 132Z')
  for (const x of [138,344]) {
    fill(oval(x,115,40,30),'rd')
    body(box(x-24,17,48,105,22),'s','M'+(x+2)+' 10h31v125h-76v-36h45Z',
      'M'+(x-28)+' 12h51l-50 47Z')
  }
  place(242,301,.47,1,()=>body(tick,'g','M23 268L211 338L504 74L219 458Z'))
}))
icon('trophy','Leaderboard and achievements',()=>tilt(7,()=>{
  const handle='M152 87H60Q17 87 26 148Q37 250 171 284L179 237Q80 219 76 136H160Z'
  body(handle,'y','M25 176L177 236L191 302L37 267Z','M7 79H145V102H48L16 141Z')
  group('translate(500 0) scale(-1 1)',()=>body(handle,'y','M18 208L176 220V302H12Z','M29 81H183V104H55Z'))
  body('M218 268H283L289 355Q294 373 345 394L341 418H153L155 394Q211 372 212 354Z','y',
       'M192 276L224 332H259L259 390L344 412L370 359L297 255Z')
  body('M104 79Q110 274 210 305Q249 322 288 305Q389 275 395 79Z','y',
       'M95 77H412V123H80Z M119 195Q260 339 349 83H407V323H122Z',
       'M145 117H204L219 230Q154 219 145 117Z')
  body('M91 48Q250 19 409 48Q424 52 420 75L414 94Q411 103 395 103H105Q87 103 86 90L81 62Q80 51 91 48Z','y',
       'M322 38H439V112H283Z','M75 41L264 20L219 60L83 72Z')
  body('M147 388H353Q366 388 370 403L381 451Q384 465 365 465H133Q116 465 119 451L130 403Q133 388 147 388Z','sd')
  fill('M134 408L328 405L304 428H132Z','s')
  body(box(199,400,102,54,9),'y','M200 436L302 429V461H200Z')
}))
icon('ticket','Reward ticket',()=>tilt(-16,()=>{
  const d='M45 110H455Q476 110 476 132V188C398 190 400 310 476 312V368Q476 390 455 390H45Q24 390 24 369V312C101 308 103 192 24 188V132Q24 110 45 110Z'
  body(d,'y','M9 357Q303 383 488 226L508 403H6Z',
       'M6 105H332L296 143H69L25 174Z')
  for (const y of [132,198,264,330]) fill(box(336,y,15,39,7),'yd')
  place(198,248,.79,6,()=>fill(stamp,'rd'))
  place(198,240,.79,6,()=>fill(stamp,'r'))
}))

// Settings and state
icon('gear','Settings',()=>tilt(9,()=>{
  const teeth=[]
  for(let i=0;i<8;i++) {
    const a=i*Math.PI/4
    for(const [x,y] of [[-52,-166],[-43,-222],[43,-222],[52,-166]]) {
      teeth.push([250+x*Math.cos(a)-y*Math.sin(a),242+x*Math.sin(a)+y*Math.cos(a)])
    }
  }
  // Opposite winding creates a clear, through-cut axle hole.
  const hole='M169 242a81 81 0 1 0 162 0a81 81 0 1 0 -162 0Z'
  const gear=poly(teeth,11)+hole
  for (let depth=24;depth>=4;depth-=4) {
    group('translate('+(depth/6)+' '+depth+')',()=>{
      ink+=paint(gear,'k','k',31/zoom)
      fill(gear,'sd')
    })
  }
  body(gear,'s','M33 332Q310 415 423 116L498 189L460 469H93Z',
       'M8 242L24 25H354L278 110Q151 106 120 244Z')
  clip(gear,()=>{
    group('translate(0 10)',()=>fill(oval(250,242,104)+hole,'sl'))
    fill(oval(250,242,96)+hole,'sd')
  })
  edge(hole)
}))
icon('lock','Locked item or reward',()=>tilt(9,()=>{
  body('M103 238V167C103 -29 397 -29 397 167V238H321V164C321 71 179 71 179 164V238Z','s',
       'M93 204H190V245H92Z M281 24Q362 80 350 165V244H406V53Z',
       'M88 167H127Q148 56 283 47L232 -2H98Z')
  body('M56 228Q56 185 103 184H353L409 195Q444 202 444 243V419Q444 453 394 467L348 476H106Q56 476 56 423Z','yd')
  body(box(56,184,343,291,49),'y',
       'M35 405Q230 498 401 271V495H36Z',
       'M47 330L157 221L312 221L359 175H49Z')
  keyhole(227,332,1.12)
}))
icon('clock','Time remaining',()=>{
  body(oval(250,250,222),'r','M41 329Q347 404 423 90L505 292L384 485H93Z',
       'M17 271Q101 71 342 60L236 -1L31 64Z')
  body(oval(250,250,170),'w','M60 295Q126 98 363 131L333 45L93 84Z')
  for(let a=0;a<360;a+=90) tilt(a,()=>fill(box(238,94,24,46,9),'sd'))
  edge('M167 200L250 252L332 156','k',37)
  fill(oval(250,252,31),'k')
  fill(oval(250,252,15),'r')
})
const bigStar='M224 46Q249 2 275 46L334 157L451 173Q502 181 468 220L381 308L401 430Q408 474 366 455L250 396L136 455Q94 474 100 429L118 308L32 220Q-4 180 47 173L166 157Z'
function goldStar() {
  body(bigStar,'y','M85 440Q283 334 357 153L522 166L427 493H53Z',
       'M10 180L172 94L249 1L241 103L197 187L55 206Z')
}
icon('star','Favourite and progress star',()=>tilt(9,goldStar))
function greenTick() {
  body(tick,'g','M1 228L202 346L490 77L510 130L201 449Z',
       'M6 235L106 120L207 228L410 2L438 58L202 272L110 193Z')
}
icon('check','Confirmed or completed',greenTick)
icon('equipped','Equipped item',()=>{
  body(oval(250,250,222),'g','M27 318Q317 446 450 98L498 324L375 487H93Z',
       'M12 234Q212 94 389 96L318 13H82Z')
  place(251,268,.734,2,()=>body(tick,'w','M1 238L206 361L498 82L534 128L205 453Z'))
})
icon('music','Music volume',()=>tilt(-5,()=>{
  const notes='M144 319V108Q144 82 169 78L432 35Q457 31 457 56V332C457 424 300 462 281 387C264 326 339 285 391 300V164L210 194V379C210 470 48 505 34 431C22 361 86 323 144 319Z'
  body(notes,'p',
       'M19 426C85 465 186 413 184 345L180 167L424 124L458 27H479V453H295L267 376Q390 413 425 327L425 154L220 188V480H17Z',
       'M118 316L179 277V110L401 72L443 17H118Z M40 406Q53 338 130 346L105 375Z M286 366Q313 310 378 323L350 350Z')
}))
icon('speaker','Sound effects volume',()=>tilt(-8,()=>{
  body(box(26,153,225,199,61),'s','M21 255L223 244V377H21Z',
       'M24 128H248V194H31Z')
  body('M117 154C192 140 262 66 339 40L345 463Q313 458 229 401L117 351Z','y',
       'M83 267Q206 299 319 296L356 487L95 369Z',
       'M93 147L340 17L306 96L113 197Z')
  body(oval(346,251,122,212),'y','M217 286Q367 411 464 224L481 385L351 496L241 425Z',
       'M219 208L221 64L332 10L450 44Q298 63 219 208Z')
  body(oval(347,248,81,161),'sd')
  clip(oval(347,248,78,158),()=>{
    fill('M242 282L427 176L452 379L357 422Z','s')
    body(oval(261,248,83,79),'w','M248 259Q297 243 337 204L366 313L271 337Z')
  })
}))
icon('monitor','Display and graphics settings',()=>tilt(-5,()=>{
  body('M197 355H300L313 408L372 422Q385 425 386 448Q385 463 362 463L138 456Q117 456 118 440Q118 423 132 420L186 405Z','s',
       'M156 346L170 388L264 392L283 426L393 449V346Z M103 435L410 442V476H97Z',
       'M104 422L202 403L266 411L211 427Z')
  body('M28 103Q28 51 84 51L409 73Q469 77 470 127V307Q470 361 413 364L90 378Q28 380 28 330Z','sd')
  body('M28 96Q28 49 75 50L391 68Q434 71 434 116V316Q434 361 394 364L75 379Q28 381 28 337Z','s',
       'M31 324L459 319V384H22Z','M19 285V30H348L315 94L88 91Z')
  const glass='M68 111Q68 90 91 91L375 104Q395 105 395 126V294Q395 313 375 314L89 322Q68 322 68 304Z'
  body(glass,'b','M51 298L417 202L427 347H49Z','M4 200L123 68L258 67L51 289Z M110 305L300 82L344 88L153 305Z')
  fill(oval(231,344,11),'g')
}))

icon('motion','Reduced motion setting',()=>tilt(19,()=>{
  // Running shoe in toe-off. A single uninterrupted curve defines the outsole.
  const upper='M51 182Q51 158 77 161L137 178L197 126Q223 108 241 138L259 168Q278 197 327 216L410 231Q471 241 469 299Q463 378 284 386L145 363L32 366Q13 363 24 318Z'
  body(upper,'r',
       'M23 241L114 296Q152 310 224 286C281 269 326 307 382 302L481 265V403H19Z',
       'M230 139L294 190Q334 219 408 221L459 259L356 252Q307 251 268 225Z')
  body('M53 163Q59 138 89 151L124 167Q144 173 156 155L180 117Q202 97 226 119L239 140L191 203Q166 241 111 219L46 193Z','w',
       'M40 172Q145 225 201 165L250 122V254H30Z')
  clip(upper,()=>fill('M20 216L89 243L127 317L12 297Z','y'))
  edge('M51 182L24 318')
  for(const [x,y,a] of [[238,189,33],[296,217,27]]) {
    place(x,y,1,a,()=>body(box(233,211,34,78,15),'w','M227 270L279 253V300H225Z'))
  }
  body('M25 295L112 305Q174 310 222 324Q367 354 452 280Q465 267 474 283Q490 316 449 352Q392 408 263 400L119 373L99 384L34 379Q17 378 17 355Z','w',
       'M13 344L120 346Q398 426 489 286V430H0Z')
}))
icon('joystick','Controls and input',()=>tilt(-6,()=>{
  body('M33 313L196 244L464 297L466 366Q467 388 444 396L312 458Q292 467 267 461L53 396Q32 390 32 367Z','b',
       'M28 369L292 435L295 362L488 273V479H29Z')
  body('M52 288L192 242Q210 236 226 239L449 283Q483 293 452 314L308 376Q291 385 268 379L50 325Q9 310 52 288Z','b',
       'M16 306L288 354L464 287L487 329L305 401H31Z',
       'M8 306L161 219L326 226L90 307Z')
  body(oval(210,304,84,38),'sd')
  body('M151 300L195 252L254 255L270 307Q227 336 151 300Z','s','M138 276L264 296L262 321L143 307Z')
  group('rotate(24 208 293)',()=>body(box(178,106,60,194,20),'s',
       'M176 114H255V307H224V204H172Z','M169 183L202 207L204 279H162Z'))
  body(oval(284,137,123,117),'r','M161 145C238 239 370 165 368 53L436 128L341 277H182Z',
       'M184 128Q187 48 296 45L266 94Z')
  body(box(326,276,66,34,15),'yd')
  body(oval(359,276,33,15),'y')
}))
function bean(x,y,rx,ry,angle) {
  group('translate('+x+' '+y+') rotate('+angle+') scale('+rx/64+' '+ry/86+')',()=>{
    body(oval(0,0,64,86),'y',
         'M-85 25Q32 83 52 -53L80 50L3 105L-79 62Z',
         'M-47 -9Q-53 -64 10 -71L-7 -32Z')
  },Math.sqrt(rx*ry/(64*86)))
}
icon('paw','Pets and companions',()=>tilt(-9,()=>{
  bean(68,204,53,75,-26)
  bean(180,118,60,86,-10)
  bean(324,114,59,86,13)
  bean(437,213,51,74,25)
  body('M242 224C299 224 323 265 351 303C376 336 414 355 404 403Q390 473 318 458C283 450 254 435 216 445Q113 477 95 416C74 362 118 339 144 303Q191 223 242 224Z','y',
       'M73 392Q272 423 339 284L429 356L405 476H91Z',
       'M130 371L192 274Q214 242 262 248L238 293Z')
}))
icon('heart','Like or favourite',()=>tilt(-8,()=>{
  body('M249 125C319 12 474 48 474 187C474 281 369 374 276 442Q250 461 224 442C123 367 26 286 26 186C26 53 179 6 249 125Z','r',
       'M47 271C177 392 436 231 417 75L527 192L331 471H139Z',
       'M65 199C62 128 111 87 180 110Q198 120 183 138L91 211Q70 224 65 199Z')
}))

// Social and rankings
function member(c) {
  const shoulders='M49 409C49 307 139 244 249 244C374 244 451 324 451 410Q451 433 422 443Q248 504 78 444Q46 432 49 409Z'
  body(shoulders,c,
       'M25 409Q226 475 374 281L483 353V489H57Z',
       'M71 392Q77 310 196 275L165 327Z')
  clip(shoulders,()=>fill('M132 274Q238 414 372 281L240 228Z',c+'d'))
  edge(shoulders)
  body(oval(249,164,132,142),c,
       'M111 185Q316 288 351 53L420 182L305 344H129Z',
       'M151 157Q150 65 252 54L230 106Z')
}
icon('invite','Invite a friend',()=>{
  place(210,240,.933,0,()=>member('b'))
  const plus=poly([[337,248],[417,248],[417,317],[484,317],[484,397],[417,397],
    [417,467],[337,467],[337,397],[267,397],[267,317],[337,317]],15)
  body(plus,'g','M250 369Q412 400 498 289L511 481H257Z',
       'M274 342L355 342L362 278H395L424 238H317V301H260Z')
})
icon('group','Community and group rewards',()=>{
  place(121,215,.54,-8,()=>member('p'))
  place(387,218,.54,8,()=>member('g'))
  place(251,276,.726,0,()=>member('b'))
})
function medal(metal,cloth) {
  body('M98 289L20 449L103 434L157 493L249 323L343 493L397 434L480 449L402 289Z',cloth,
       'M37 366Q246 475 466 359L427 250H74Z',
       'M50 444L89 360L117 373L91 436Z M306 384L345 373L378 475L352 485Z')
  body(oval(250,207,195,192),metal,
       'M37 268Q282 364 412 70L475 260L363 416H69Z',
       'M33 213Q170 60 382 62L303 -6H65Z')
  fill(oval(250,206,150,149),metal+'l')
  fill(oval(250,201,150,149),metal+'d')
  fill(oval(250,210,142),metal)
}
for (const [rank,metal,cloth] of [['gold','y','r'],['silver','s','b'],['bronze','t','g']]) {
  icon('medal_'+rank,rank[0].toUpperCase()+rank.slice(1)+' rank medal',()=>medal(metal,cloth),
       'Leave the face empty for an overlaid rank number. Face centre (256, 215), clear radius 128 px.')
}

// Wearables
icon('hat','Red top hat',()=>tilt(-14,()=>{
  body('M27 336Q54 283 244 287Q443 279 472 342Q484 388 412 415C244 475 1 437 27 336Z','r',
       'M16 340Q174 459 491 330L468 423L171 480L43 410Z',
       'M13 336Q129 295 180 330L122 362Z')
  body('M79 105L423 103L393 333C389 383 130 391 114 339Z','r',
       'M71 100L441 80L415 352L279 373L343 170L91 151Z',
       'M119 138L186 148L190 258L147 279Z')
  body('M102 261Q242 308 405 260L396 334C380 391 128 384 113 340Z','sd')
  fill('M136 283L216 295L219 339L143 323Z','s')
  body(oval(251,101,175,55),'r',
       'M50 104Q260 61 410 122L451 44H60Z',
       'M66 61L221 23L297 67L123 113Z')
}))
function boot() {
  body('M111 140L337 116L325 273Q322 301 364 305Q454 309 465 377L462 434Q448 476 275 463L223 442L137 450Q112 452 108 430L95 377Z','b',
       'M93 132L363 95V214L109 216Z M82 255Q141 370 277 369Q357 423 491 350L466 484H86Z',
       'M257 197L303 186L297 282L238 327Z M342 317Q408 302 449 352L374 344Z')
  body('M73 109Q71 90 91 86L337 63Q364 62 363 82V147Q366 163 340 166L98 189Q80 193 79 168Z','b',
       'M301 58L267 185L374 183V45Z','M51 83L284 54L251 101L62 124Z')
  body('M98 392L221 386C287 401 371 436 461 384Q474 378 473 397L470 431Q466 459 390 469Q321 484 214 447L188 464L117 464Q96 464 96 446Z','w',
       'M75 437L193 429Q384 493 482 397L484 490H73Z')
  // Two broad feathers, swept back from a round ankle pivot.
  body('M197 334C87 337 37 276 35 241L95 248Q12 216 15 135Q16 114 33 126C98 168 174 145 228 219Q252 255 232 309Z','w',
       'M11 151Q90 237 155 234L97 248Q144 274 198 263L217 352L62 315Z')
  body(oval(213,299,56),'y','M146 315Q222 313 250 255L277 346L187 372Z',
       'M153 284L177 238H225L210 264Z')
}
icon('boots','Winged speed boots',()=>{
  place(325,181,.674,-1,boot)
  place(185,313,.74,6,boot)
})
icon('wand','Magic wand',()=>{
  group('rotate(45 245 245)',()=>{
    body(box(201,193,88,334,27),'p',
         'M260 164L253 471L190 505V548H310V157Z',
         'M213 216H236L232 432L211 462Z')
    body(box(188,241,114,80,12),'y',
         'M260 208L259 305H181V338H317V199Z',
         'M186 242L241 230L219 301H182Z')
  })
  place(317,174,.734,-17,goldStar)
})
icon('crown','Royal crown',()=>tilt(-8,()=>{
  body('M25 121Q20 96 43 108L148 194L231 57Q248 31 266 56L354 194L460 105Q483 89 476 121L414 389Q243 439 82 391Z','y',
       'M34 366Q259 326 297 93L353 183L497 87L411 432H41Z',
       'M148 207L235 38L264 48L222 179Z M18 108L80 146L102 304L53 250Z')
  body('M73 361Q248 329 425 361L417 414Q415 436 397 434Q251 416 103 434Q84 436 81 414Z','y',
       'M50 408L237 388L329 349H438L425 455L57 445Z',
       'M67 347L227 330L175 375L65 390Z')
  function gem(x,y,s,a,c) {
    place(x,y,s,a,()=>{
      const stone=poly([[250,161],[317,249],[250,339],[183,249]],15)
      body(stone,c,'M164 246L245 270L340 219L307 342H211Z',
           'M168 242L249 152L232 224L173 258Z')
    })
  }
  gem(120,277,.641,-14,'b')
  gem(379,277,.641,13,'b')
  gem(250,237,1.005,0,'r')
}))

// Export centred straight-alpha sprites. Sampling in premultiplied space
// avoids ringing on the thin silhouettes and discolouration on bright UI.
function svg(draw,view,pixels,magnification) {
  brush=ink=''
  serial=0
  scale=1
  zoom=magnification
  draw()
  return Buffer.from('<svg xmlns="http://www.w3.org/2000/svg" width="'+pixels+'" height="'+pixels+
    '" viewBox="'+view.join(' ')+'" stroke-linecap="round" stroke-linejoin="round">'+ink+brush+'</svg>')
}
function bounds(data,size) {
  let l=size,t=size,r=0,b=0
  for(let y=0;y<size;y++) for(let x=0;x<size;x++) {
    if(data[(y*size+x)*4+3]) {
      l=Math.min(x,l)
      t=Math.min(y,t)
      r=Math.max(x+1,r)
      b=Math.max(y+1,b)
    }
  }
  return {x:(l+r)/2,y:(t+b)/2,longest:Math.max(r-l,b-t)}
}
async function raster({name,draw}) {
  let ratio=1,cx,cy
  for (let i=0;i<2;i++) {
    const probe=svg(draw,[-130,-130,760,760],760,ratio)
    const {x,y,longest}=bounds(await sharp(probe).ensureAlpha().raw().toBuffer(),760)
    cx=x-130
    cy=y-130
    ratio=471/longest
  }
  const span=512/ratio
  const scene=svg(draw,[cx-span/2,cy-span/2,span,span],1536,ratio)
  const data=await sharp(scene).ensureAlpha().raw().toBuffer()
  const pixels=Buffer.alloc(512*512*4)
  for(let y=0;y<512;y++) for(let x=0;x<512;x++) {
    const j=(y*512+x)*4
    let a=0,r=0,g=0,b=0
    for(let v=0;v<3;v++) for(let u=0;u<3;u++) {
      const i=((3*y+v)*1536+3*x+u)*4
      const w=data[i+3]
      a+=w
      r+=data[i]*w
      g+=data[i+1]*w
      b+=data[i+2]*w
    }
    pixels[j+3]=Math.round(a/9)
    if(a===2295) {
      pixels[j]=Math.round(r/a)
      pixels[j+1]=Math.round(g/a)
      pixels[j+2]=Math.round(b/a)
    } else {
      pixels[j]=11
      pixels[j+1]=13
      pixels[j+2]=28
    }
  }
  const {x,y,longest}=bounds(pixels,512)
  if (longest<461 || longest>481 || Math.hypot(x-256,y-256)>2)
    throw Error(name+' has unexpected dimensions '+[x,y,longest])
  return sharp(pixels,{raw:{width:512,height:512,channels:4}}).png().toBuffer()
}
async function sheet(images) {
  const width=1440
  const bigRows=Math.ceil(images.length/9)
  const smallRows=Math.ceil(images.length/17)
  const height=bigRows*160+smallRows*72+24
  const layers=[]
  for(const [index,background] of ['#1f6fe8','#ffb400'].entries()) {
    layers.push({input:{create:{width,height,channels:3,background}},left:0,top:index*height})
    for(const [size,columns,pitch,offset] of [[150,9,160,6],[56,17,72,bigRows*160+12]]) {
      for (let i=0;i<images.length;i++) {
        const row=Math.floor(i/columns)
        const count=Math.min(columns,images.length-row*columns)
        const left=(width-count*pitch)/2+i%columns*pitch+(pitch-size)/2
        const top=height*index+offset+row*pitch+(pitch-size)/2
        const input=await sharp(images[i]).resize(size).png().toBuffer()
        layers.push({input,top,left})
      }
    }
  }
  await sharp({create:{width,height:2*height,channels:3,background:'#1f6fe8'}})
    .composite(layers).png().toFile(output('contact_sheet.png'))
}
async function build() {
  if (new Set(icons.map(item=>item.name)).size!==34 || icons.length!==34) throw Error('Expected 34 unique icons')
  const manifest=[],prompts={},images=[]
  for(const icon of icons) {
    const file=icon.name+'.png'
    const image=await raster(icon)
    fs.writeFileSync(output(file),image)
    images.push(image)
    prompts[file]='vector'
    manifest.push({file,width:512,height:512,purpose:icon.purpose,generator:'build_icons.cjs',
      notes:'Original vector artwork for this project. Three-tone cel shading, 3x area sampling, straight alpha.'+
        (icon.notes?' '+icon.notes:'')})
  }
  await sheet(images)
  for (const [file,data] of Object.entries({prompts,manifest}))
    fs.writeFileSync(output(file+'.json'),JSON.stringify(data,null,2)+'\n')
}
build().catch(error=>{console.error(error); process.exitCode=1})

