import {test} from 'node:test';
import assert from 'node:assert/strict';
import {RevisionReadCache, cacheableCollection} from '../src/read-cache.js';
test('read cache separates shop, revision and field queries and does not share mutable rows', () => {
 const c=new RevisionReadCache(), key=c.key('shop-a',1,'products');
 c.set(key,[{id:'p',nested:{price:'100'}}]);
 const first=c.get(key)!; first[0].nested.price='1';
 assert.equal(c.get(key)![0].nested.price,'100');
 assert.equal(c.get(c.key('shop-b',1,'products')),undefined);
 assert.equal(c.get(c.key('shop-a',2,'products')),undefined);
 assert.equal(c.get(c.key('shop-a',1,'products','brand','A')),undefined);
 assert.equal(cacheableCollection('members'),false);
 assert.equal(cacheableCollection('integrations'),false);
});
test('read cache expires, enforces capacity and avoids oversized entries', () => {
 let now=0; const c=new RevisionReadCache(10,120,()=>now);
 c.set('a',[{id:'a',label:'x'.repeat(50)}]); c.set('b',[{id:'b',label:'x'.repeat(50)}]);
 assert.equal(c.get('a'),undefined); assert(c.get('b'));
 c.set('large',[{value:'x'.repeat(200)}]); assert.equal(c.get('large'),undefined);
 now=10; assert.equal(c.get('b'),undefined);
 c.set('a',[]); assert.deepEqual(c.get('a'),[]); c.clear(); assert.equal(c.get('a'),undefined);
});
