// 运行 node tool/anime_index.mjs [本地 data.json] 更新离线目录。
import fs from 'node:fs';
import {gzipSync} from 'node:zlib';
const version = '0.3.240';
const url = 'https://cdn.jsdelivr.net/npm/bangumi-data@' + version + '/dist/data.json';
const db = process.argv[2] ? JSON.parse(fs.readFileSync(process.argv[2])) : await (await fetch(url)).json();
const providers = {
  bilibili:'哔哩哔哩', bilibili_hk_mo_tw:'哔哩哔哩（港澳台）', bilibili_hk_mo:'哔哩哔哩（港澳）', bilibili_tw:'哔哩哔哩（台湾）',
  qq:'腾讯视频',iqiyi:'爱奇艺',youku:'优酷',mgtv:'芒果 TV',acfun:'AcFun',gamer:'巴哈姆特动画疯',gamer_hk:'动画疯（香港）',
  netflix:'Netflix',disneyplus:'Disney+',crunchyroll:'Crunchyroll',prime:'Prime Video',abema:'ABEMA',
  unext:'U-NEXT',danime:'d 动画商店',nicovideo:'Niconico',viu:'Viu',mytv:'myTV SUPER',
  muse_tw:'木棉花 TW',muse_hk:'木棉花 HK',ani_one:'Ani-One',ani_one_asia:'Ani-One Asia',youtube:'YouTube',letv:'乐视视频'
};
const index = new Map();
for (const item of db.items) {
  const id = item.sites.find(x=>x.site==='bangumi')?.id;
  if (!/^[0-9]+$/.test(id)) continue;
  const names = [...new Set([...(item.titleTranslate?.['zh-Hans']||[]),item.title,...(item.titleTranslate?.['zh-Hant']||[]),...(item.titleTranslate?.en||[])].filter(Boolean))];
  if (!names.length) continue;
  const row = index.get(id) || [id,names,(item.begin||'').slice(0,10),item.type,{}];
  for (const s of item.sites) {
    const label = providers[s.site];
    if (!label || !s.id || !/^[\w.\/-]+$/.test(s.id)) continue;
    const link = db.siteMeta[s.site].urlTemplate.replace('{{id}}',s.id);
    if(link.startsWith('https://'))row[4][label] = link;
  }
  index.set(id,row);
}
const rows = [...index.values()].sort((a,b)=>b[2].localeCompare(a[2]));
console.log(rows.length,rows.filter(r=>Object.keys(r[4]).length).length,new Set(rows.flatMap(r=>Object.keys(r[4]))).size);
fs.mkdirSync('assets/media',{recursive:true});
fs.writeFileSync('assets/media/anime.json.gz',gzipSync(JSON.stringify(rows),{level:9}));

// 当季的播出时刻，应用联网前先用这一份。字段和 lib/features/media/airtime.dart 的 trimBangumiData 一致。
const now = Date.now(), month = 30 * 864e5;
const airSites = ['bangumi','bilibili','qq','iqiyi','youku','mgtv','acfun','gamer','ani_one','muse_tw','muse_hk','viu'];
const air = db.items.filter(item => {
  const begin = Date.parse(item.begin);
  if (Number.isNaN(begin)) return false;
  if (item.end) return Date.parse(item.end) > now - month;
  return /\/P\d+[DW]$/.test(item.broadcast || '') || begin > now - month;
}).map(item => ({
  title: item.title, begin: item.begin, broadcast: item.broadcast, end: item.end,
  titleTranslate: {'zh-Hans': item.titleTranslate?.['zh-Hans']},
  sites: item.sites.filter(s => airSites.includes(s.site)).map(({site, id, begin, broadcast}) => ({site, id, begin, broadcast})),
}));
console.log('air', air.length);
fs.writeFileSync('assets/media/anime_air.json.gz',gzipSync(JSON.stringify({version, asOf: new Date(now).toISOString(), items: air}),{level:9}));
