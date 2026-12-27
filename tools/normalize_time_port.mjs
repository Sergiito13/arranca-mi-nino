// Optional acquisition-product importer. No HTTP, no third-party dependencies.
// Run at repository root with node tools/normalize_time_port.mjs.
import {readFileSync, writeFileSync, mkdirSync} from 'node:fs'
import {createHash} from 'node:crypto'
import assert from 'node:assert/strict'

const input = '.time-review/port-geodata/'
const base = 'game/world/subida_al_time/'
const out = base + 'port/'
const survey = JSON.parse(readFileSync(out+'survey_20261227.json','utf8'))
const read = (name, dir = input) => JSON.parse(readFileSync(dir + name + '.json','utf8').replace(/^\uFEFF/,''))
const sha = name => createHash('sha256').update(readFileSync(input+name)).digest('hex')
const round = x => Number(x.toFixed(3))
const osm = read('osm_raw'), manifest = read('manifiesto-mapa',base)
const {utm_east_m:E,utm_north_m:N} = manifest.origin
const routes = read('route')

const rows = readFileSync(input+'mdt5.asc','latin1').split(/\r?\n/)
const i0 = rows.findIndex(s=>s.startsWith('ncols'))
const [cols,nrows,x0,y0,step] = rows.slice(i0,i0+5).map(line=>Number(line.trim().split(/\s+/)[1]))
assert.equal(step,5)
const dem = rows.slice(i0+5,i0+5+nrows).map(s=>s.trim().split(/\s+/).map(Number))
assert(dem.every(row=>row.length===cols))
function height(x,z) {
  const u=(x+E-x0)/step-0.5, v=nrows-0.5-(N-z-y0)/step
  const i=Math.floor(u), j=Math.floor(v), a=u-i, b=v-j
  const value = (dem[j][i]*(1-a)+dem[j][i+1]*a)*(1-b)+(dem[j+1][i]*(1-a)+dem[j+1][i+1]*a)*b
  assert(Number.isFinite(value))
  return round(value)
}
// WGS84 -> UTM zone 28N. Same truncated transverse Mercator series as
// route_normalize.py used for the existing REGCAN95 reference frame.
function project({lat,lon}) {
  const a=6378137,e=0.0066943799901413165,ep=e/(1-e),k=0.9996
  const p=lat*Math.PI/180, l=(lon+15)*Math.PI/180, s=Math.sin(p),c=Math.cos(p)
  const t=Math.tan(p)**2,C=ep*c*c,A=c*l,R=a/Math.sqrt(1-e*s*s)
  const M=a*((1-e/4-3*e**2/64-5*e**3/256)*p-(3*e/8+3*e**2/32+45*e**3/1024)*Math.sin(2*p)
    +(15*e**2/256+45*e**3/1024)*Math.sin(4*p)-35*e**3/3072*Math.sin(6*p))
  const x=500000+k*R*(A+(1-t+C)*A**3/6+(5-18*t+t*t+72*C-58*ep)*A**5/120)-E
  const z=N-k*(M+R*Math.tan(p)*(A*A/2+(5-t+9*C+4*C*C)*A**4/24+(61-58*t+t*t+600*C-330*ep)*A**6/720))
  return [round(x),round(z)]
}
const ways = new Map(osm.elements.filter(s=>s.type==='way'&&s.geometry).map(s=>[s.id,s]))
const tags = w=>Object.fromEntries(Object.entries(w.tags||{}).filter(([k])=>
  ['highway','ref','oneway','junction','lanes','surface','bridge','lit','sidewalk','width','barrier','man_made','natural','building','building:levels','roof:shape','height','amenity','service','traffic_sign'].includes(k)))
const pt = g=>{const [x,z]=project(g); return [x,z,height(x,z)]}
const roadIds = [183191639,183191637,56347637,985533064,56002880,56002879,56346204,997799245,1231178149,
  26205705,1356167703,56347636,26205385,35813804,895300801,895300805,895300809,895300811,1009329780,
  1011315326,249825756,996321858,996164231,34857569,670823162,244433153,183191633,55986054,
  967064261,103362472,1157881168,183191638,56002882,80194638,199372517,1194684331,56002881,56002883,245089452]
const roads = {}
for(const id of roadIds) {
  const w=ways.get(id)
  assert(w && !['footway','pedestrian','path','steps'].includes(w.tags.highway) && w.tags.access!=='private')
  roads[id]={tags:tags(w),nodes:w.nodes,points:w.geometry.map(pt)}
}
const route = routes.map(t=>{
  const [x,z,y]=pt(t)
  assert(Math.hypot(x-(t.easting-E),z-(N-t.northing))<0.003)
  return [x,z,y,round(t.chainage_m),t.node,t.way_id]
})
// Retain measured elevations on long OSM chords. Raw centreline DEM
// samples and the original 53 junction nodes are stored separately.
const profile=[]
for(let i=0;i<route.length-1;i++){
  const [x,z,,s]=route[i], [u,v,,t]=route[i+1]
  const steps=Math.ceil((t-s)/5)
  for(let k=0;k<steps;k++){
    const f=k/steps, px=x+(u-x)*f,pz=z+(v-z)*f
    profile.push([round(px),round(pz),height(px,pz),round(s+(t-s)*f)])
  }
}
profile.push(route.at(-1).slice(0,4))
const river=ways.get(239193217)
assert.equal(river.tags.intermittent,"yes")
const channel={id:river.id,intermittent:true,points:river.geometry.map(project)}
const buildings=[],lines=[],signs=[]
const present=new Set(read('buildings',base).map(w=>w.osm_id))
for(const w of ways.values()) {
  const t=w.tags||{}
  if(!t.building && !['pier','breakwater'].includes(t.man_made) &&
    !['coastline','cliff'].includes(t.natural) && !['wall','retaining_wall','guard_rail'].includes(t.barrier)) continue
  const points=w.geometry.map(project)
  if(!points.some(([x,z])=>x>=-1120&&x<205&&z>123&&z<2020&&Math.abs(x+z*0.68-190)<570)) continue
  if(t.building) {
    if(present.has(w.id)||points.length<4||w.nodes[0]!==w.nodes.at(-1)) continue
    buildings.push({id:w.id,points:points.slice(0,-1),tags:tags(w)})
  } else {
    if(points.length>200) continue
    lines.push({id:w.id,points,tags:tags(w)})
  }
}
for(const n of osm.elements) {
  if(n.type!=='node'||!n.tags?.traffic_sign) continue
  const [x,z]=project(n)
  if(x<-550&&x>-840&&z>1190&&z<1856) signs.push({id:n.id,type:n.tags.traffic_sign,point:[x,z]})
}
const ref = read('imagery_sources')
const sources={
  retrieved:'2026-12-25',osm_timestamp:osm.osm3s.timestamp_osm_base,
  osm:{license:'ODbL 1.0',credit:'© OpenStreetMap contributors',url:'https://www.openstreetmap.org/copyright',
    query:readFileSync(input+'osm_query.txt','utf8').trim(),sha256:sha('osm_raw.json')},
  dem:{credit:'IGN/CNIG/SCNE PNOA-LiDAR MDT05',license:'CC BY 4.0',url:'https://servicios.idee.es/wcs-inspire/mdt',
    epsg:4083,bbox:[x0,y0,x0+step*cols,y0+step*nrows],step,sha256:sha('mdt5.asc')},
  crops:{...manifest.sources.cultivos,sha256:sha('cultivos_lp.zip')},
  pnoa:{credit:'IGN/CNIG/SCNE PNOA máxima actualidad',license:'CC BY 4.0',pixel_m:0.2,
    requests:ref.filter(([name])=>name.startsWith('ortho_')).map(([name,url,bytes,hash])=>{
      assert.equal(sha(name),hash)
      return {name,url,sha256:hash}
    })},
  official:{credit:'GRAFCAN / IDECanarias Callejero, visual reference only',epsg:32628,
    service:'https://idecan2.grafcan.es/ServicioWMS/Callejero',
    references:[0,4,8,12,16,19].map(i=>({station:i,sha256:sha('official_'+String(i).padStart(2,'0')+'.png')}))},
  commons:read('commons_sources').map(({file,source,date,license,license_url,artist,sha256})=>
    ({file,source,date,license,license_url,author:artist.replace(/<[^>]+>/g,''),sha256}))
}
assert.equal(sources.crops.sha256,manifest.sources.files['cultivos_lp.zip'].sha256)
assert.equal(route.length,53)
const atlas={origin:manifest.origin,order:'local east, local -north, absolute MDT05 elevation (metres); LP-120 adds chainage, OSM node and incoming way',
  route,profile,channel,roads,buildings,lines,signs}
// Replay the verified corridor revision after the initial normalizer. Preserve
// the station datum, untouched side streets and features outside the polygon.
function applyPortOsm(atlas, delta) {
  const {routeNode, profileTail} = delta
  const original = atlas.route.filter(row => row[4] !== routeNode[4])
  assert.equal(original.length, 53)
  assert.deepEqual(original.slice(-2).map(row => row[4]), [2557603737, 1935581168])
  assert.deepEqual(original.at(-2).slice(0, 4), profileTail[0])
  assert.deepEqual(original.at(-1).slice(0, 4), profileTail.at(-1))
  atlas.route = [...original.slice(0, -1), routeNode, original.at(-1)]
  atlas.profile = [...atlas.profile.filter(row => row[3] < profileTail[0][3]), ...profileTail]
  for (const id of delta.removeRoads) delete atlas.roads[id]
  Object.assign(atlas.roads, delta.roads)
  for (const key of ['buildings', 'lines', 'signs']) {
    for (const feature of delta[key]) {
      const i = atlas[key].findIndex(row => row.id === feature.id)
      if (i < 0) atlas[key].push(feature)
      else atlas[key][i] = feature
    }
  }
  atlas.crossings = delta.crossings
  return atlas
}

// The second acquisition is a clipped update. It cannot replace distant
// context in the original atlas. Elevations and stations retain the same datum.
applyPortOsm(atlas,survey.osm)
function measured(rows) {
  let prev=-1
  return rows.map(([s,l,r,uncertainty,note,tile,east,north,bearing])=>{
    assert(s>prev && l<0 && r>0 && uncertainty>0 && [east,north,bearing].every(Number.isFinite))
    assert(survey.sources.pnoa.tiles[tile].name==='pn'+String(tile).padStart(2,'0')+'.jpg')
    prev=s
    return [s,l,r,uncertainty,note,tile]
  })
}
atlas.widths=measured(survey.LP120)
atlas.quay_widths=measured(survey.QuayAccess)
atlas.aprons=survey.aprons.map(([side,a,b,c,d,depth])=>{
  assert(Math.abs(side)===1 && a<b && b<c && c<d && depth>0)
  return [side,a,b,c,d,depth]
})
atlas.palms=survey.palms.map(([,x,z])=>[x,z])
atlas.trees=survey.trees_pn05
atlas.industrial_roofs=survey.roofs_pn05
sources.revision={retrieved:survey.sources.retrieved, details:'survey_20261227.json',
  osm_timestamp:survey.sources.osm.osm_timestamp, section_count:atlas.widths.length,
  quay_section_count:atlas.quay_widths.length, imagery:survey.sources.pnoa.mosaic,
  sha256:createHash('sha256').update(readFileSync(out+'survey_20261227.json','utf8').replace(/\r\n/g,'\n')).digest('hex')}
mkdirSync(out,{recursive:true})
writeFileSync(out+'atlas.json',JSON.stringify(atlas)+'\n')
writeFileSync(out+'sources.json',JSON.stringify(sources,null,2)+'\n')
console.log('LP-120:',atlas.route.length,'nodes,',atlas.route.at(-1)[3],'m;',Object.keys(roads).length,'ways,',buildings.length,'new footprints,',lines.length,'lines')
