import fs from 'node:fs';
import zlib from 'node:zlib';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

// Polish existing Thrixel pieces. All unrelated mesh buffers, UVs,
// pivots, topology and plate texture are retained byte-for-byte. The existing
// door lettering receives only a palette and three-pixel contrast treatment.
const root = path.dirname(path.dirname(fileURLToPath(import.meta.url)));
const original = path.join(root, 'game/vehicles/corsa_cicar_thrixel.glb');
const output = path.join(root, 'game/vehicles/corsa_cicar_thrixel_polished.glb');
const source = fs.readFileSync(original);
if (source.toString('ascii', 0, 4) !== 'glTF' || source.readUInt32LE(4) !== 2)
  throw new Error('Expected GLB v2');
const jsonLength = source.readUInt32LE(12);
const doc = JSON.parse(source.subarray(20, 20 + jsonLength));
const binHeader = 20 + jsonLength;
let bin = Buffer.from(source.subarray(binHeader + 8, binHeader + 8 + source.readUInt32LE(binHeader)));
const targets = new Set(['bumper_front', 'bumper_rear', 'grilles_front', 'rear_valance']);
const smooth = (a, b, x) => {
  const t = Math.max(0, Math.min(1, (x-a)/(b-a)));
  return t*t*(3-2*t);
};
const bell = (center, width, x) => Math.exp(-(((x-center)/width)**2));

function displacement(front, trim, x, y, z) {
  const ax = Math.abs(x), depth = Math.abs(z);
  // Return into the untouched side panels, allowing the rounded center to
  // project beyond the original shell. Keep badge and plate recesses seated.
  const blend = smooth(front ? .80 : .77, front ? .91 : .88, depth) * (1-smooth(.48,.60,ax));
  const height = front ? .51 : .47;
  const envelope = smooth(.125,.22,y) * (1-smooth(height-.10,height,y));
  const shoulder = 1-.22*smooth(.46,.625,ax);
  const creaseCenter = front ? .355 : .365;
  const crease = .018*bell(creaseCenter,.062,y)-.009*bell(creaseCenter+.059,.035,y);
  const plateLow = front ? .31 : .205;
  const plateHigh = front ? .465 : .36;
  const plate = (1-smooth(.185,.265,ax))*smooth(plateLow-.045,plateLow,y)*(1-smooth(plateHigh,plateHigh+.055,y));
  const lower = front ? .009*bell(.17,.055,y) : .015*bell(.18,.08,y);
  const reveal = trim ? .024*(1-smooth(.25,.32,y))*(1-smooth(.46,.60,ax)) : 0;
  const darkOpening=(1-smooth(.43,.50,ax))*(1-smooth(front?.235:.20,front?.31:.27,y));
  return (front?1:-1)*(blend*(.062*envelope*shoulder+crease+lower)*(1-.99*plate)*(1-.68*darkOpening)+reveal);
}

function vectorAccessor(index) {
  const a=doc.accessors[index], view=doc.bufferViews[a.bufferView];
  if(a.type!=='VEC3'||a.componentType!==5126||view.buffer!==0||a.sparse)
    throw Error('Unsupported accessor '+index);
  const offset=(view.byteOffset||0)+(a.byteOffset||0), stride=view.byteStride||12;
  return {a,read(i){ return [0,1,2].map(k=>bin.readFloatLE(offset+i*stride+k*4));},
    write(i,values){values.forEach((v,k)=>bin.writeFloatLE(v,offset+i*stride+k*4));}};
}

const owners=new Map();
for(const node of doc.nodes) if(node.mesh!==undefined)
  for(const primitive of doc.meshes[node.mesh].primitives)
    for(const index of [primitive.attributes.POSITION,primitive.attributes.NORMAL])
      if(index!==undefined) {
        const set=owners.get(index)||new Set();set.add(node.name);owners.set(index,set);
      }
function edit(node, origin) {
  const front=node.name==='bumper_front'||node.name==='grilles_front';
  const trim=node.name==='grilles_front'||node.name==='rear_valance';
  for(const primitive of doc.meshes[node.mesh].primitives) {
    const pi=primitive.attributes.POSITION, ni=primitive.attributes.NORMAL;
    for(const index of [pi,ni]) if(owners.get(index)?.size!==1)
      throw Error('Shared geometry; refusing to alter another part');
    const pos=vectorAccessor(pi), normals=vectorAccessor(ni);
    const lo=[Infinity,Infinity,Infinity], hi=[-Infinity,-Infinity,-Infinity];
    for(let i=0;i<pos.a.count;i++) {
      const p=pos.read(i), n=normals.read(i);
      const q=p.map((v,k)=>v+origin[k]);
      const move=displacement(front,trim,...q);
      // Map normals with the inverse-transpose Jacobian. The small finite
      // differences account for the crease, plate mask and curved flanks.
      const e=.0001, grad=q.map((_,k)=>{
        const a=[...q],b=[...q];a[k]+=e;b[k]-=e;
        return (displacement(front,trim,...a)-displacement(front,trim,...b))/(2*e);
      });
      const dz=1+grad[2];
      if(dz<.05) throw Error('Non-monotone surface transform');
      const nz=n[2]/dz, v=[n[0]-grad[0]*nz,n[1]-grad[1]*nz,nz];
      const length=Math.hypot(...v);
      normals.write(i,length>1e-8?v.map(x=>x/length):n);
      p[2]+=move;pos.write(i,p);
      const stored=pos.read(i);
      stored.forEach((x,k)=>{lo[k]=Math.min(lo[k],x);hi[k]=Math.max(hi[k],x);});
    }
    pos.a.min=lo;pos.a.max=hi;
  }
}
let edited=0;
function visit(index,parent) {
  const node=doc.nodes[index];
  if(node.rotation||node.scale||node.matrix) throw Error('Unexpected nontranslation root');
  const origin=(node.translation||[0,0,0]).map((v,k)=>v+parent[k]);
  if(targets.has(node.name)){edit(node,origin);edited++;}
  for(const child of node.children||[]) visit(child,origin);
}
for(const index of doc.scenes[doc.scene||0].nodes) visit(index,[0,0,0]);
if(edited!==targets.size) throw Error('Some named parts were missing');
function crc32(data) {
  let crc=0xffffffff;
  for(const byte of data) {
    crc^=byte;
    for(let i=0;i<8;i++) crc=(crc>>>1)^((crc&1)?0xedb88320:0);
  }
  return (crc^0xffffffff)>>>0;
}
function pngChunk(type,data) {
  const block=Buffer.alloc(data.length+12);
  block.writeUInt32BE(data.length);block.write(type,4);data.copy(block,8);
  block.writeUInt32BE(crc32(block.subarray(4,8+data.length)),8+data.length);
  return block;
}
function enhanceDoorTexture(png) {
  if(png[24]!==8||png[25]!==2||png[28]!==0) throw Error('Unsupported original door image format');
  const w=png.readUInt32BE(16),h=png.readUInt32BE(20),row=w*3;
  const chunks=[];
  for(let pos=8;pos<png.length;) {
    const n=png.readUInt32BE(pos),type=png.toString('ascii',pos+4,pos+8);
    if(type==='IDAT') chunks.push(png.subarray(pos+8,pos+8+n));
    pos+=n+12;
  }
  const raw=zlib.inflateSync(Buffer.concat(chunks)),pixels=Buffer.alloc(row*h);
  const paeth=(a,b,c)=>{const p=a+b-c,pa=Math.abs(p-a),pb=Math.abs(p-b),pc=Math.abs(p-c);return pa<=pb&&pa<=pc?a:pb<=pc?b:c;};
  for(let y=0;y<h;y++) {
    const filter=raw[y*(row+1)];
    for(let x=0;x<row;x++) {
      const k=y*row+x,a=x>=3?pixels[k-3]:0,b=y?pixels[k-row]:0,c=y&&x>=3?pixels[k-row-3]:0;
      pixels[k]=(raw[y*(row+1)+1+x]+(filter===0?0:filter===1?a:filter===2?b:filter===3?Math.floor((a+b)/2):paeth(a,b,c)))&255;
    }
  }
  const out=Buffer.from(pixels);
  const blue=0x07788e,flower=0xf07414,paint=0xffce05;
  for(let y=0;y<h;y++) for(let x=0;x<w;x++) {
    const k=y*row+x*3,c=pixels.readUIntBE(k,3);
        let nearBlue=false;
    if(c===paint&&x>=3&&x<w-3&&y>=3&&y<h-3){
      // Three source pixels make the existing thin glyphs readable without
      // replacing their font, size or layout.
      for(let d=-3;d<=3&&!nearBlue;d++) {
        const extent=Math.floor(Math.sqrt(9-d*d));
        for(let e=-extent;e<=extent;e++) if(pixels.readUIntBE(k+d*row+e*3,3)===blue){nearBlue=true;break;}
      }
    }
    if(c===blue||nearBlue)out.writeUIntBE(0x00485c,k,3);
    else if(c===flower)out.writeUIntBE(0xd3600c,k,3);
    else if(c===paint)out.writeUIntBE(0xe4b333,k,3);
  }
  // RGB filter 0. Match the body paint and retain the original printed motif.
  const scan=Buffer.alloc((row+1)*h);
  for(let y=0;y<h;y++)out.copy(scan,y*(row+1)+1,y*row,(y+1)*row);
  return Buffer.concat([png.subarray(0,8),pngChunk('IHDR',png.subarray(16,29)),pngChunk('IDAT',zlib.deflateSync(scan,{level:9})),pngChunk('IEND',Buffer.alloc(0))]);
}
const door=doc.images.find(image=>image.name==='Canarias_Door');
const doorView=doc.bufferViews[door.bufferView];
const doorOffset=doorView.byteOffset||0;
const newDoor=enhanceDoorTexture(bin.subarray(doorOffset,doorOffset+doorView.byteLength));
doorView.byteOffset=bin.length;doorView.byteLength=newDoor.length;
bin=Buffer.concat([bin,newDoor,Buffer.alloc((4-newDoor.length%4)%4)]);
doc.buffers[0].byteLength=bin.length;
// Source mesh/material IDs remain intact. Modify PBR parameters only, and
// give rear lettering a dedicated darker chrome instead of changing wheel alloy.
const linear = value => {
  const x = value/255;
  return x <= .04045 ? x/12.92 : ((x+.055)/1.055)**2.4;
};
const color = hex => [16,8,0].map(shift => linear((hex>>shift)&255)).concat(1);
function finish(prefix, hex, metal, rough) {
  const matches = doc.materials.filter(m=>m.name.startsWith(prefix));
  if(matches.length!==1) throw Error('Expected material '+prefix);
  const p=matches[0].pbrMetallicRoughness;
  if(hex!==null)p.baseColorFactor=color(hex);
  p.metallicFactor=metal;p.roughnessFactor=rough;
  return matches[0];
}
finish('01 •',0xe4b333,.065,.45);
finish('02 •',0xb47c14,.055,.51);
finish('03 •',0x654311,0,.62);
finish('Canarias_Door',null,.065,.45);
finish('04 •',0x171b23,.13,.39);
finish('05 •',0x13181f,.04,.48);
finish('06 •',0x293744,.15,.32);
finish('07 •',0x20232b,.10,.53);
finish('08 •',0x0c0e12,0,.84);
finish('09 •',0x242529,0,.94);
finish('10 •',0x141519,0,.90);
finish('11 •',0xbac0c9,.78,.28);
finish('12 •',0x686f7b,.73,.36);
finish('13 •',0xe1e5eb,.86,.24);
finish('14 •',0x353a43,.62,.40);
finish('15 •',0x283544,.27,.32);
finish('16 •',0x91a9be,.67,.24);
const daylight=finish('17 •',0xdae9f4,.12,.27);
if(daylight.extensions?.KHR_materials_emissive_strength)
  daylight.extensions.KHR_materials_emissive_strength.emissiveStrength=.70;
daylight.emissiveFactor=[.24,.38,.55];
finish('18 •',0x4c1021,.10,.38);
finish('19 •',0xc20c25,.10,.30);
const tailLight=finish('20 •',0xe41928,.10,.31);
tailLight.emissiveFactor=[.19,.006,.009];
finish('CICAR_Plates',null,0,.60);
const rearLetters=doc.nodes.find(node=>node.name==='CORSA');
const lettering=doc.meshes[rearLetters.mesh].primitives[0];
const chrome=structuredClone(doc.materials[lettering.material]);
chrome.name='CORSA | graphite chrome';
chrome.pbrMetallicRoughness.baseColorFactor=color(0x48515b);
chrome.pbrMetallicRoughness.metallicFactor=.62;
chrome.pbrMetallicRoughness.roughnessFactor=.37;
lettering.material=doc.materials.length;
doc.materials.push(chrome);

// Both mirror assemblies share neither their position nor normal buffers.
// Flatten the cap into a more swept shape while retaining the inner mount.
function reshapeMirror(node) {
  const sign=node.name==='mirror_L'?1:-1;
  const anchor=-sign*.101;
  for(const primitive of doc.meshes[node.mesh].primitives) {
    const pi=primitive.attributes.POSITION,ni=primitive.attributes.NORMAL;
    if(owners.get(pi)?.size!==1||owners.get(ni)?.size!==1) throw Error('Shared mirror geometry');
    const pos=vectorAccessor(pi), normals=vectorAccessor(ni);
    const lo=[Infinity,Infinity,Infinity],hi=[-Infinity,-Infinity,-Infinity];
    const scale=[.90,.73,.88];
    for(let i=0;i<pos.a.count;i++){
      const p=pos.read(i),n=normals.read(i);
      pos.write(i,[anchor+(p[0]-anchor)*scale[0],p[1]*scale[1],p[2]*scale[2]]);
      const v=n.map((x,k)=>x/scale[k]),len=Math.hypot(...v);
      normals.write(i,len>1e-8?v.map(x=>x/len):n);
      pos.read(i).forEach((x,k)=>{lo[k]=Math.min(lo[k],x);hi[k]=Math.max(hi[k],x);});
    }
    pos.a.min=lo;pos.a.max=hi;
  }
}
for(const node of doc.nodes.filter(n=>n.name==='mirror_L'||n.name==='mirror_R')) reshapeMirror(node);

// CICAR plate texture and all unrelated accessors stay byte-identical.

const json=Buffer.from(JSON.stringify(doc));
const jsonPad=Buffer.alloc((4-json.length%4)%4,0x20);
const header=Buffer.alloc(20);header.write('glTF');header.writeUInt32LE(2,4);
header.writeUInt32LE(20+json.length+jsonPad.length+8+bin.length,8);
header.writeUInt32LE(json.length+jsonPad.length,12);header.write('JSON',16);
const chunk=Buffer.alloc(8);chunk.writeUInt32LE(bin.length);chunk.write('BIN\0',4,'ascii');
fs.writeFileSync(output,Buffer.concat([header,json,jsonPad,chunk,bin]));
console.log('Edited named original parts:', [...targets].join(', '), '; mirror caps, PBR finishes and existing door ink polished.');
