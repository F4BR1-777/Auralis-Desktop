import {readFileSync} from 'node:fs';
import vm from 'node:vm';
import assert from 'node:assert/strict';
const src=readFileSync(new URL('../public/app.js',import.meta.url),'utf8');
const fn=src.match(/function sortedTracks\(ts\)\{[^\n]+\}/)[0];
const prefs={sort:'title'};
const sort=vm.runInNewContext(`(${fn})`,{prefs});
const tracks=[{title:'Zeta',artist:'Ana',album:'B',added:2},{title:'Alfa',artist:'Zoe',album:'A',added:1}];
for(const [key,expected] of [['title','Alfa'],['artist','Zeta'],['album','Alfa'],['recent','Zeta']]){prefs.sort=key;assert.equal(sort(tracks)[0].title,expected);}
assert.equal(tracks[0].title,'Zeta');
console.log('5 pruebas de ordenamiento correctas.');
