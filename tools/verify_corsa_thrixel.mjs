import assert from 'node:assert/strict';
import fs from 'node:fs';
import { createHash } from 'node:crypto';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root=path.dirname(path.dirname(fileURLToPath(import.meta.url)));
function read(name) {
  const b=fs.readFileSync(path.join(root,'game/vehicles',name));
  const l=b.readUInt32LE(12);
  return {bytes:b, doc:JSON.parse(b.subarray(20,20+l)), bin:b.subarray(28+l)};
}
const source=read('corsa_cicar_thrixel.glb'), result=read('corsa_cicar_thrixel_polished.glb');
assert.equal(createHash('sha256').update(source.bytes).digest('hex'),'31a132c5e9462e540fbb3ecf206b49b97edf858698c855af32983cfda1786897');
assert.deepEqual(result.doc.nodes,source.doc.nodes,'Original node hierarchy and pivots retained');
assert.equal(result.doc.images.length,2);
assert.equal(result.doc.meshes.length,40);
const sculpted=new Set(['bumper_front','bumper_rear','grilles_front','rear_valance','mirror_L','mirror_R']);
const mutable=new Set();
for(const node of source.doc.nodes) {
  if(node.mesh===undefined)continue;
  const before=source.doc.meshes[node.mesh].primitives;
  const after=result.doc.meshes[node.mesh].primitives;
  assert.equal(after.length,before.length);
  for(let i=0;i<before.length;i++){
    const a=before[i],b=after[i];
    assert.deepEqual(b.attributes,a.attributes);
    assert.equal(b.indices,a.indices);
    if(node.name!=='CORSA')assert.equal(b.material,a.material);
    if(sculpted.has(node.name)){
      mutable.add(a.attributes.POSITION);
      mutable.add(a.attributes.NORMAL);
    }
  }
}
function bytes(file,index){
  const a=file.doc.accessors[index],v=file.doc.bufferViews[a.bufferView];
  return file.bin.subarray(v.byteOffset||0,(v.byteOffset||0)+v.byteLength);
}
let changed=0,unchanged=0;
for(let i=0;i<source.doc.accessors.length;i++){
  const a=source.doc.accessors[i],b=result.doc.accessors[i];
  assert.equal(b.count,a.count);
  if(mutable.has(i)){
    if(!bytes(source,i).equals(bytes(result,i)))changed++;
  }else{
    assert.ok(bytes(source,i).equals(bytes(result,i)),'Changed unrelated accessor '+i);
    unchanged++;
  }
}
assert.ok(changed>0);
function image(file,name){
  const i=file.doc.images.find(x=>x.name===name),v=file.doc.bufferViews[i.bufferView];
  return file.bin.subarray(v.byteOffset||0,(v.byteOffset||0)+v.byteLength);
}
assert.ok(image(source,'CICAR_Plates').equals(image(result,'CICAR_Plates')));
assert.ok(!image(source,'Canarias_Door').equals(image(result,'Canarias_Door')));
function partBounds(file,name){
  const node=file.doc.nodes.find(x=>x.name===name);
  const a=file.doc.meshes[node.mesh].primitives.map(x=>file.doc.accessors[x.attributes.POSITION]);
  return {min:[0,1,2].map(k=>Math.min(...a.map(v=>v.min[k]))),max:[0,1,2].map(k=>Math.max(...a.map(v=>v.max[k])))};
}
assert.ok(partBounds(result,'bumper_front').max[2]>partBounds(source,'bumper_front').max[2]);
assert.ok(partBounds(result,'bumper_rear').min[2]<partBounds(source,'bumper_rear').min[2]);
for(const name of ['mirror_L','mirror_R']){
  const a=partBounds(source,name),b=partBounds(result,name);
  assert.ok(b.max[1]-b.min[1]<(a.max[1]-a.min[1])*.8);
}
console.log('Thrixel: 40 original pieces,',unchanged,'unrelated accessors byte-identical,',changed,'permitted position/normal accessors changed; wheel geometry, topology, pivots and original plates intact.');
