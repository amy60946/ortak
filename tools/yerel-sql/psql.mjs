// küçük psql: dosyayı komut komut çalıştırır (her komut ayrı işlem), \set, \gset, \i, \ir, :'ad'
import { PGlite } from '@electric-sql/pglite'; import { pgcrypto } from '@electric-sql/pglite/contrib/pgcrypto'; import fs from 'fs'; import path from 'path'; import { execSync } from 'child_process';
const D=new URL('.',import.meta.url).pathname;
export const ac=async()=>new PGlite({extensions:{pgcrypto},loadDataDir:new Blob([fs.readFileSync(D+'sema.tar')])});
let son=0;   // deneme saati milisaniye duyarlı: art arda iki komut aynı ana düşmesin (gerçek sunucuda mikrosaniye)
export async function calistir(db,dosya,vars={},not){
  const s=fs.readFileSync(dosya,'utf8'); let i=0,b='',par=0; const n=s.length;
  const gonder=async(gset)=>{ const q=b; b=''; par=0; if(!q.replace(/--.*$/gm,'').trim()) return; while(Date.now()===son); son=Date.now(); let r; try{ r=await db.exec(q,not?{onNotice:not}:undefined) }catch(x){ if(vars.ON_ERROR_STOP==='off') return; throw x } if(gset!==undefined){const row=r[r.length-1].rows[0]; for(const k in row) vars[gset+k]=String(row[k])} };
  while(i<n){ const c=s[i], two=s.slice(i,i+2);
    if(two==='--'){const e=s.indexOf('\n',i); const j=e<0?n:e; b+=s.slice(i,j); i=j; continue}
    if(two==='/*'){let d=1,j=i+2; while(j<n&&d){if(s.startsWith('/*',j)){d++;j+=2}else if(s.startsWith('*/',j)){d--;j+=2}else j++} b+=s.slice(i,j); i=j; continue}
    if(c==="'"){const esc=/(^|[^a-z0-9_])e$/i.test(b.slice(-2)); let j=i+1; for(;;){ if(esc&&s[j]==='\\'){j+=2;continue} if(s[j]==="'"){ if(s[j+1]==="'"){j+=2;continue} break } j++ } b+=s.slice(i,j+1); i=j+1; continue}
    if(c==='"'){const j=s.indexOf('"',i+1); b+=s.slice(i,j+1); i=j+1; continue}
    if(c==='$'){const m=/^\$([a-zA-Z_][a-zA-Z0-9_]*)?\$/.exec(s.slice(i,i+80)); if(m&&!/[a-z0-9_]$/i.test(b)){const j=s.indexOf(m[0],i+m[0].length)+m[0].length; b+=s.slice(i,j); i=j; continue}}
    if(c===':'&&s[i+1]!==':'&&s[i-1]!==':'){const m=/^:('?)([a-zA-Z_][a-zA-Z0-9_]*)\1/.exec(s.slice(i,i+80)); if(m&&m[2] in vars){b+=m[1]?"'"+vars[m[2]].replaceAll("'","''")+"'":vars[m[2]]; i+=m[0].length; continue}}
    if(c==='\\'){const e=s.indexOf('\n',i); const j=e<0?n:e, l=s.slice(i,j).trim(); i=j; const [k,...a]=l.slice(1).split(/\s+/);
      if(k==='gset'){await gonder(a[0]??'')} else if(k==='ir'||k==='i'){const y=a.join(' ').replace(/:'?([a-zA-Z_]\w*)'?/g,(m,v)=>vars[v]??m); await calistir(db,k==='ir'?path.resolve(path.dirname(dosya),y):y,vars,not)}
      else if(k==='set'){const v=a.slice(1).join(' '); vars[a[0]]=v[0]==='`'?execSync(v.slice(1,-1),{shell:'/bin/bash',env:{...process.env,ORTAK_TEST_DIR:path.dirname(dosya)}}).toString().replace(/\n$/,''):v.replace(/^'|'$/g,'')} else if(k!=='echo') throw new Error('bilinmeyen \\'+k); continue}
    if(c==='(')par++; if(c===')')par--;
    b+=c; i++; if(c===';'&&par<=0&&!atomik(b)) await gonder(); }
  await gonder();
}
const atomik=b=>/\bbegin\s+atomic\b/i.test(b)&&!/\bend\s*;$/i.test(b);
if(process.argv[2]&&process.argv[1].endsWith("/psql.mjs")){ const f=process.argv[2]; const db=await ac(); await db.exec(`set track_functions='all'`); let s='gecti',e='';
  try{ await calistir(db,f,{},process.env.V?x=>console.log(x.message):undefined); if(!process.env.YALIN){ await calistir(db,path.join(path.dirname(f),'after_each_isolation.sql'),{},x=>{ if(/^yalıtım/.test(x.message)) e=x.message }) } }catch(x){s='KALDI';e=x.message+' '+(x.where??'').slice(0,200); try{await db.exec('rollback')}catch{}}
  try{ await db.exec('reset role'); await db.exec('select pg_stat_force_next_flush()'); const r=(await db.query(`select funcname n, calls::int c, total_time t from pg_stat_user_functions where schemaname='public' and calls>0`)).rows; fs.mkdirSync(D+'kapsam',{recursive:true}); fs.writeFileSync(D+'kapsam/'+path.basename(f)+'.json',JSON.stringify({s,r})) }catch(x){e+=' KAPSAM '+x.message}
  console.log(s,path.basename(f),e.slice(0,260).replace(/\n/g,' ')); process.exit(0) }
