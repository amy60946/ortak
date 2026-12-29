import { PGlite } from '@electric-sql/pglite'; import { pgcrypto } from '@electric-sql/pglite/contrib/pgcrypto';
import fs from 'fs';
// Boş veritabanına canlıyı taklit eden temel + bütün göçler + öneriler (iki kez) kurulur, sema.tar olarak saklanır
const D=new URL('.',import.meta.url).pathname;
const R=D+'../../supabase/'; const t=Date.now();
const db=new PGlite({extensions:{pgcrypto}}); 
const run=async f=>{let s=fs.readFileSync(f,'utf8'); try{await db.exec(s)}catch(e){console.log('HATA',f.split('/').pop(),e.message,e.where?.slice(0,200)??''); process.exit(1)}};
await run(R+'test/supabase_stub.sql');
for(const f of fs.readdirSync(R+'migrations').filter(f=>f.endsWith('.sql')).sort()) await run(R+'migrations/'+f);
for(const f of fs.readdirSync(R+'proposed').filter(f=>f.endsWith('.sql')).sort()){await run(R+'proposed/'+f);await run(R+'proposed/'+f)}
await 0;const b=await db.dumpDataDir('none'); fs.writeFileSync(D+'sema.tar',Buffer.from(await b.arrayBuffer())); console.log('tamam',(Date.now()-t)/1000,'sn');
process.exit(0)
