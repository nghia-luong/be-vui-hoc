// Lists the fixed phrases of the app (one per line) so the server can prepare them in advance: node tts/server/make_phrases.js
const fs=require('fs'),vm=require('vm');const html=fs.readFileSync(require('path').join(__dirname,'../../index.html'),'utf8');
const names=['NUM','VERBS','teacher','SHAPES','LET','GHEP','ON','TN','DAU','VOC','READ','ITEMS','PRAISE','CO'];
let code='';for(const n of names){const m=html.match(new RegExp('^const '+n+'=[\\s\\S]*?;$','m'));if(!m)throw n;code+=m[0].replace(/^const /,'var ')+'\n'}
const c={};vm.createContext(c);vm.runInContext(code,c);
const o=new Set();const add=t=>String(t).split('|').map(x=>x.trim()).filter(x=>x&&x!=='_').forEach(x=>o.add(c.teacher(x)));
[...html.matchAll(/say\('([^'$]+)'\)/g)].forEach(m=>add(m[1]));
c.NUM.forEach(add);c.PRAISE.forEach(add);c.CO.forEach(add);Object.values(c.ON).forEach(add);Object.values(c.SHAPES).forEach(add);Object.values(c.TN).forEach(add);
['Chưa đúng rồi. Con thử lại nhé!','Con nhìn kỹ lại nào!','Gần đúng rồi, con cố lên nhé!','Con đọc theo cô nhé'].forEach(add);
c.LET.forEach(l=>{add(l[1]);add(l[2]);add('Đây là chữ '+l[1])});c.GHEP.forEach(g=>add(g[0]));c.DAU.forEach(d=>add(d[0]));c.VOC.forEach(v=>add(v[0]));c.ITEMS.forEach(i=>add(i[0]));c.READ.forEach(r=>{add(r[0]);add(r[2])});
fs.writeFileSync(require('path').join(__dirname,'phrases.txt'),[...o].join('\n')+'\n');console.log(o.size);
