// Run with node --test scripts/pwa.test.mjs after building the Pages site.
import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import vm from 'node:vm';

const read = file => readFileSync(new URL('../app/build/web/' + file, import.meta.url));
const scope = 'https://nash1969.github.io/CHRISMA_CHRIS_Downloads/';

test('standalone entry point, scoped assets and iPhone icon', () => {
  const html = read('index.html').toString();
  assert.ok(html.includes('<base href="/CHRISMA_CHRIS_Downloads/">'));
  assert.match(html, /rel="manifest" href="manifest.json"/);
  assert.match(html, /apple-mobile-web-app-capable" content="yes"/);
  assert.match(html, /rel="apple-touch-icon" sizes="180x180" href="icons\/apple-touch-icon.png"/);
  assert.ok(html.includes('serviceWorker.register'));
  const manifest = JSON.parse(read('manifest.json'));
  assert.equal(manifest.display, 'standalone');
  for (const key of ['id', 'scope', 'start_url']) {
    assert.equal(new URL(manifest[key], scope).href, scope);
  }
  assert.deepEqual(manifest.icons.map(i => i.sizes), ['192x192', '512x512']);
  for (const icon of [...manifest.icons, {src:'icons/apple-touch-icon.png',sizes:'180x180'}]) {
    const data = read(icon.src);
    assert.equal(data.toString('ascii',1,4),'PNG');
    assert.equal(data.readUInt32BE(16)+'x'+data.readUInt32BE(20), icon.sizes);
  }
  assert.doesNotMatch(read('flutter_bootstrap.js').toString(), /serviceWorkerVersion:\s*"/);
});

test('offline fallback handles only app navigation and never intercepts gameplay', async () => {
  const events = {};
  let online = false;
  const self = {registration:{scope}, addEventListener:(key,fn)=>events[key]=fn};
  vm.runInNewContext(read('sw.js').toString(), {
    self, URL, Response, fetch:async () => {
      if (!online) throw Error('offline');
      return new Response('online');
    }
  });
  function run(url, mode='navigate', method='GET') {
    let result;
    events.fetch({request:{url,mode,method}, respondWith:value=>{result=value;}});
    return result;
  }
  assert.equal(run('https://example.org/rest/v1/'),undefined);
  assert.equal(run(scope+'main.dart.js','no-cors'),undefined);
  assert.equal(run(scope,'navigate','POST'),undefined);
  assert.equal(run(scope+'other'),undefined);
  for (const url of [scope,scope+'index.html?test=1']) {
    const offline = await run(url);
    assert.equal(offline.status,503);
    assert.equal(offline.headers.get('cache-control'),'no-store');
    assert.match(await offline.text(), /Try again/);
  }
  online = true;
  assert.equal(await (await run(scope)).text(),'online');
});
