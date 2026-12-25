import assert from 'node:assert/strict';
import {decodeHealth,syncAck} from './health.mjs';
// Captured step packet from Fit3-App (GPL-3.0-only); identical to Swift check.
const b=Buffer.from('82 03 E0 19 27 07 01 05 30 8F 19 45 01 F4 8E 19 45 02 30 8F 19 45 03 80 C8 A4 00 10 08 00 00 00 11 E0 16 F2 40 12 67 67 EB 3E 13 F2 19 E0 3E 14 00 00 00 00 15 08 00 00 00 16 C8 1B 00 00 17 03 00 05 E4 8F 19 45 01 A8 8F 19 45 02 E4 8F 19 45 03 80 C8 A4 00 10 15 00 00 00 11 E0 A6 67 41 12 C3 02 EE 3F 13 13 50 A4 3F 14 00 00 00 00 15 15 00 00 00 16 E0 38 00 00 17 03 00'.replace(/ /g,''),'hex');
const now=1790454960;
assert.deepEqual(decodeHealth(b,now).filter(s=>s.kind==='steps').map(s=>s.value),[8,21]);
assert.equal(decodeHealth(b,now).length,6);
assert.equal(decodeHealth(b.subarray(0,-3),now),null);
assert.equal(syncAck(b).toString('hex'),'4202e0192704020101');
function vital(type,field,value){const t=Buffer.alloc(4);t.writeUInt32LE(now-631152000-60);const row=Buffer.concat([Buffer.from([1]),t,Buffer.from([field,value])]);const len=Buffer.alloc(4);len.writeUInt32LE(row.length);return Buffer.concat([Buffer.from([0x82,3,0xe0,1,0,type,0]),len,row,Buffer.from([5,0])]);}
assert.equal(decodeHealth(vital(10,32,75),now)[0].value,75);
assert.equal(decodeHealth(vital(112,169,97),now)[0].value,97);
assert.equal(decodeHealth(vital(112,169,3),now),null);
assert.equal(decodeHealth(vital(10,32,75).subarray(0,9),now),null);
const chunks=[Buffer.from([0x82,3,0xe0,1,0,17,0])];const st=now-631152000-120;
for(const id of [1,2,3,5,82,85,151,153]){const field=Buffer.alloc(id===85?17:5);field[0]=id;if(id!==85)field.writeUInt32LE(id===1?st:id===2?st+60:id===82?40003:0,1);chunks.push(field);}
assert.equal(decodeHealth(Buffer.concat(chunks),now)[0].value,40003);
console.log('9 health checks passed (JS diagnostic mirror)');
