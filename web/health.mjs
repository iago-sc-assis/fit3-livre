// GPL-3.0-only; diagnostic mirror of HealthCodec.swift. Not wired to the browser UI.
const epoch = 631152000;
const u32=(b,i)=> b.readUInt32LE(i);
const date=(b)=>u32(b,0)+epoch;
const valid=(a,z,now)=>a>=946684800&&z>=a&&z<=now+300&&z-a<=129600;
const record=(kind,start,end,value)=>({kind,start,end,value});
export function syncAck(b){return b.length>=6&&b[0]===0x82&&b[2]===0xe0?Buffer.from([0x42,2,0xe0,b[3],b[4],4,2,1,1]):null;}
export function decodeHealth(input,now=Date.now()/1000){
  const b=Buffer.from(input); if(!syncAck(b)||b.length<7)return null;
  const type=b[5]; if(![7,10,17,112].includes(type))return null;
  let i=6;const out=[];
  try{
    for(let n=0;n<10000;n++){
      const more=b[i++];if(more!==0&&more!==1)return null;const f={};
      const read=(id,width,limit=b.length)=>{if(i+width>limit||f[id])throw Error('field');f[id]=b.subarray(i,i+width);i+=width;};
      if(type===7||type===17){const exp=type===7?[5,1,2,3,16,17,18,19,20,21,22,23]:[1,2,3,5,82,85,151,153];for(const expected of exp){const id=b[i++];if(type===7?id!==expected:!exp.includes(id))return null;read(id,type===7&&id===23?1:id===85?16:4);}}
      else{const len=u32(b,i);i+=4;const end=i+len;if(!len||len>65536||end>b.length)return null;while(i<end){const id=b[i++];let w;if([1,2,3,5,151,153].includes(id))w=4;else if(type===10){w=[32,33,34,35].includes(id)?1:id===36?-1:id===37?2:0;}else{w=id===117?16:[169,170,171,172].includes(id)?1:id===173?2:id===174?4:id===175?-1:0;}if(!w)return null;if(w===-1){if(i+4>end)return null;const len=u32(b,i);i+=4;if(len>65536||i+len>end)return null;i+=len;}else read(id,w,end);}}
      if(type===7){const a=date(f[1]),z=date(f[2]),count=u32(f[16],0),distance=f[17].readFloatLE(),calories=f[19].readFloatLE();if(!valid(a,z,now)||a===z||count>100000||u32(f[20],0)>count||u32(f[21],0)>count||!(distance>=0&&distance<=100000)||!(calories>=0&&calories<=10000))return null;out.push(record('steps',a,z,count),record('distance',a,z,distance),record('calories',a,z,calories));}
      else if(type===17){const a=date(f[1]),z=date(f[2]),kind=u32(f[82],0);if(!valid(a,z,now)||a===z||kind<40001||kind>40004)return null;out.push(record('sleepStage',a,z,kind));}
      else{const a=date(f[2]??f[1]),v=f[type===10?32:169]?.[0];if(!valid(a,a,now)||v===undefined||!(type===10?v>=25&&v<=250:v>=50&&v<=100))return null;out.push(record(type===10?'heartRate':'oxygen',a,a,v));}
      if(more===0)return out;
    }
  }catch{return null;}return null;
}
