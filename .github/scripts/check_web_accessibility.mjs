// Requires Node 18+ and Chrome (or set CHROME_EXECUTABLE).
// (cd example && flutter build web --no-web-resources-cdn)
// node .github/scripts/check_web_accessibility.mjs [example/build/web]
import assert from 'node:assert/strict';
import {spawn} from 'node:child_process';
import {once} from 'node:events';
import {access, mkdtemp, readFile, rm} from 'node:fs/promises';
import {createServer} from 'node:http';
import {tmpdir} from 'node:os';
import {extname, join, resolve, sep} from 'node:path';
import {setTimeout as wait} from 'node:timers/promises';

const root = resolve(process.argv[2] ?? 'example/build/web');
await access(join(root, 'index.html'));
const chrome = process.env.CHROME_EXECUTABLE ?? (process.platform === 'darwin'
  ? '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome'
  : 'google-chrome');
const mime = {
  '.html': 'text/html', '.js': 'text/javascript', '.wasm': 'application/wasm',
  '.json': 'application/json', '.svg': 'image/svg+xml',
};
const server = createServer(async (req, res) => {
  try {
    const path = decodeURIComponent(new URL(req.url, 'http://localhost').pathname);
    const file = resolve(root, '.' + (path === '/' ? '/index.html' : path));
    if (!file.startsWith(root + sep)) throw new Error('Invalid path');
    const data = await readFile(file);
    res.writeHead(200, {'Content-Type': mime[extname(file)] ?? 'application/octet-stream'});
    res.end(data);
  } catch {
    res.writeHead(404).end();
  }
});

// Chrome DevTools Protocol over a private pipe, with a disposable profile.
const profile = await mkdtemp(join(tmpdir(), 'dashronym-chrome-'));
const browser = spawn(chrome, [
  '--headless', '--remote-debugging-pipe', '--no-first-run', '--no-default-browser-check',
  '--disable-background-networking', '--host-resolver-rules=MAP * ~NOTFOUND, EXCLUDE 127.0.0.1',
  '--window-size=1200,1100', '--lang=en-US', '--log-level=3',
  '--user-data-dir=' + profile, 'about:blank',
], {stdio: ['ignore', 'ignore', 'inherit', 'pipe', 'pipe']});
const exited = new Promise(resolve => browser.once('close', resolve));
let id = 0, buffer = '', sessionId;
const pending = new Map();
browser.stdio[4].setEncoding('utf8').on('data', data => {
  const messages = (buffer + data).split('\0');
  buffer = messages.pop();
  for (const message of messages) {
    const {id, result, error} = JSON.parse(message);
    pending.get(id)?.(result, error);
  }
});
function send(method, params = {}) {
  return new Promise((resolve, reject) => {
    const request = {id: ++id, method, params, sessionId};
    const timeout = setTimeout(() => reject(new Error(method + ' timed out')), 10000);
    pending.set(id, (result, error) => {
      clearTimeout(timeout);
      pending.delete(id);
      if (error) reject(new Error(error.message));
      else resolve(result);
    });
    browser.stdio[3].write(JSON.stringify(request) + '\0');
  });
}

// CDP returns a flat list. Follow childIds in order so Chrome's actual
// aria-owns reparenting determines where a popup sits in the reading order.
async function tree() {
  const {nodes} = await send('Accessibility.getFullAXTree');
  const byId = new Map(nodes.map(n => [n.nodeId, n]));
  const list = [];
  function visit(node, parentRole, inButton = false) {
    if (!node.ignored && node.role.value !== 'InlineTextBox') {
      const role = node.role.value;
      if (role === 'button') {
        assert.ok(!inButton, 'Definition control nested inside another button');
        inButton = true;
      }
      // Do not count a button's own text as another piece of prose.
      if (parentRole !== 'button' || role !== 'StaticText') {
        list.push({
          role, name: node.name?.value, description: node.description?.value,
          element: node.backendDOMNodeId,
          ...Object.fromEntries(node.properties.map(p => [p.name, p.value.value])),
        });
      }
      parentRole = role;
    }
    for (const id of node.childIds) visit(byId.get(id), parentRole, inButton);
  }
  visit(nodes[0]);
  return list;
}

async function until(message, ready) {
  let nodes;
  for (let i = 0; i < 100; i++) {
    nodes = await tree();
    if (ready(nodes)) return nodes;
    await wait(100);
  }
  console.error(nodes.filter(n => n.name || n.focused));
  assert.fail(message);
}

async function press(key) {
  const code = {Tab: 9, Escape: 27, Enter: 13}[key];
  for (const type of ['rawKeyDown', 'keyUp']) {
    await send('Input.dispatchKeyEvent', {type, key, code: key, windowsVirtualKeyCode: code});
  }
}

async function evaluate(expression) {
  const {result, exceptionDetails} = await send('Runtime.evaluate', {
    expression, returnByValue: true, awaitPromise: true,
  });
  assert.ok(!exceptionDetails, exceptionDetails?.exception?.description);
  return result.value;
}

const buttons = nodes => nodes.filter(n => n.role === 'button');
const card = n => n.role === 'group' && n.name?.includes('Definition for SDK');
const close = n => n.role === 'button' && n.name === 'Hide definition for SDK';

async function checkOpen() {
  const nodes = await until('SDK definition missing', ns => ns.some(card) && ns.some(close));
  const [sdk] = buttons(nodes);
  assert.ok(sdk.focused && sdk.expanded);
  assert.equal(sdk.name, 'SDK', 'The definition must not change the button name');
  assert.equal(nodes.filter(card).length, 1);
  assert.equal(nodes.filter(close).length, 1);
  assert.ok(nodes.find(card).name.includes('Software Development Kit'));
  const order = [
    nodes.indexOf(sdk), nodes.findIndex(card), nodes.findIndex(close),
    nodes.findIndex(n => n.name === 'and talks directly to the same'),
  ];
  assert.ok(order.every((v, i) => i === 0 || v > order[i - 1]), 'Definition out of reading order');
  // Only inspect the inline card. Flutter also uses a separate live region
  // for announcements elsewhere in the page.
  const content = nodes.slice(order[0], order[3]);
  assert.equal(content.filter(n => n.name?.includes('Software Development Kit')).length, 1,
    'Definition repeated in the card');
}

async function checkClosed() {
  await until('SDK did not close and regain focus', ns => {
    const [sdk] = buttons(ns);
    return !ns.some(card) && !ns.some(close) &&
      sdk?.focused && sdk.name === 'SDK' && sdk.expanded === false;
  });
  // An overlay's traversal anchor need not be the currently focused element.
  const stale = await evaluate(`Array.from(document.querySelectorAll('[aria-owns]'))
    .flatMap(owner => owner.getAttribute('aria-owns').split(' '))
    .filter(id => id && !document.getElementById(id))`);
  assert.deepEqual(stale, [], 'Stale aria-owns after dismissal');
}

// Optional end-to-end virtual cursor check. The default CDP checks use
// only Node and Chrome. See .github/accessibility/README.md for setup.
async function checkReader(path) {
  const source = await readFile(path, 'base64');
  await evaluate(`(async () => {
    window.reader = (await import('data:text/javascript;base64,${source}')).virtual;
    await reader.start({container: document.body});
  })()`);
  const next = () => evaluate('(async () => { await reader.next(); return reader.lastSpokenPhrase(); })()');
  const activate = async () => {
    await evaluate('reader.act()');
    await wait(700);
  };
  let phrase = await next();
  for (let i = 0; i < 20 && !phrase.startsWith('button, SDK,'); i++) phrase = await next();
  for (const [name, definition, prose] of [
    ['SDK', 'Software Development Kit', 'and talks directly to the same'],
    ['API', 'Application Programming Interface', 'that powers the'],
  ]) {
    assert.equal(phrase, `button, ${name}, Definition for ${name}, not expanded`);
    await activate();
    assert.equal(await next(), `group, Definition for ${name} ${definition}`);
    const close = await next();
    assert.equal(close === 'group' ? await next() : close, 'button, Hide definition for ' + name);
    await activate();
    const trigger = buttons(await tree()).find(b => b.name === name);
    assert.ok(trigger.focused && trigger.expanded === false);
    assert.equal(await next(), prose, 'Reader lost its place after ' + name);
    console.log('Reader continued from', name, 'to', JSON.stringify(prose));
    if (name === 'SDK') phrase = await next();
  }
  await evaluate('reader.stop()');
}

try {
  await once(browser, 'spawn');
  server.listen(0, '127.0.0.1');
  await once(server, 'listening');
  console.log((await send('Browser.getVersion')).product);
  const {targetId} = await send('Target.createTarget', {url: 'about:blank'});
  ({sessionId} = await send('Target.attachToTarget', {targetId, flatten: true}));
  await send('Accessibility.enable');
  await send('Page.navigate', {url: 'http://127.0.0.1:' + server.address().port});
  await until('Flutter accessibility control missing', ns =>
    buttons(ns).some(n => n.name === 'Enable accessibility'));
  await evaluate('document.querySelector("flt-semantics-placeholder").click()');
  const initial = await until('Example terms missing', ns => buttons(ns).length >= 7);
  assert.deepEqual(buttons(initial).map(n => n.name), ['SDK', 'API', 'UI', 'SDK', 'UI', 'CLI', 'API']);
  assert.ok(buttons(initial).every(n => n.focusable && n.expanded === false));
  const start = initial.findIndex(n => n.name === "What's new");
  const end = initial.findIndex(n => n.name === 'Rich text stays rich');
  assert.ok(start >= 0 && end > start);
  const sentence = initial.slice(start + 1, end).filter(n => n.name);
  assert.deepEqual(sentence.map(n => n.role), [
    'StaticText', 'button', 'StaticText', 'button', 'StaticText', 'button', 'StaticText',
  ]);
  assert.deepEqual(sentence.map(n => n.name), [
    'Version 4.2 rebuilds sync on top of our new', 'SDK',
    'and talks directly to the same', 'API', 'that powers the', 'UI', 'you use every day.',
  ]);
  console.log('Verified seven collapsed term buttons and the first sentence in reading order.');

  // The title and scrollable list can receive focus before the first term.
  for (let i = 0; i < 5; i++) {
    await press('Tab');
    // Let Flutter handle focus and publish the next semantics frame.
    await evaluate('new Promise(done => requestAnimationFrame(() => requestAnimationFrame(done)))');
    if (buttons(await tree()).some(n => n.focused)) break;
  }
  await checkOpen();
  await press('Escape');
  await checkClosed();
  await press('Enter');
  await checkOpen();
  await press('Tab');
  await until('Tab skipped the close button', ns => ns.find(close)?.focused);
  await press('Enter');
  await checkClosed();
  await press('Tab');
  await until('Tab skipped API', ns => {
    const api = buttons(ns)[1];
    return api?.focused && api.expanded && api.name === 'API';
  });
  console.log('Verified SDK definition, Escape, Enter, close button, focus return and Tab to API.');

  // A browser focuses a button before it reports the press. Each press must
  // still toggle the card once, in a one-line or a wrapped paragraph.
  await press('Escape');
  const settled = () => evaluate('new Promise(done => setTimeout(done, 700))');
  const term = name => `[...document.querySelectorAll('flt-semantics-host [role=button]')]
    .find(b => b.textContent.trim() === '${name}')`;
  const state = name => evaluate(`(() => {
    const button = ${term(name)};
    const box = button.getBoundingClientRect();
    const at = [box.left + box.width / 2, box.top + box.height / 2];
    return {at, expanded: button.getAttribute('aria-expanded'),
      uncovered: document.elementFromPoint(...at) === button};
  })()`);
  const presses = {
    async mouse(name) {
      const [x, y] = (await state(name)).at;
      for (const type of ['mousePressed', 'mouseReleased']) {
        await send('Input.dispatchMouseEvent', {type, x, y, button: 'left', clickCount: 1});
      }
      await send('Input.dispatchMouseEvent', {type: 'mouseMoved', x: 0, y: 0});
    },
    async touch(name) {
      const [x, y] = (await state(name)).at;
      await send('Input.synthesizeTapGesture', {x, y, gestureSourceType: 'touch'});
    },
    // Assistive technology focuses the button, then clicks it.
    'screen reader': name => evaluate(`{ const b = ${term(name)}; b.focus(); b.click(); }`),
  };
  // A virtual cursor can lose its place if the button or its accessible
  // description changes. Close may receive focus and a click in one frame,
  // with or without the focus listener's microtask running in between.
  for (const [name, microtask] of [['SDK', false], ['API', true]]) {
    await settled();
    const trigger = ns => buttons(ns).find(b => b.name === name);
    const original = trigger(initial);
    assert.ok(original.element && original.description);
    const checkTrigger = async expanded => {
      const focused = await until(name + ' lost focus', ns => {
        const current = trigger(ns);
        return current?.focused && current.expanded === expanded;
      });
      const current = trigger(focused);
      assert.equal(current.element, original.element, name + ' was replaced');
      assert.equal(current.description, original.description, name + ' changed description');
      assert.ok(await evaluate(`document.activeElement === ${term(name)}`));
    };
    await presses['screen reader'](name);
    await checkTrigger(true);
    await until('Missing Close for ' + name,
      ns => buttons(ns).some(b => b.name === 'Hide definition for ' + name));
    await evaluate(`(async () => {
      const close = ${term('Hide definition for ' + name)};
      close.focus();
      if (${microtask}) await Promise.resolve();
      close.click();
    })()`);
    await checkTrigger(false);
    await settled();
    await checkTrigger(false);
    assert.ok(!buttons(await tree()).some(b => b.name === 'Hide definition for ' + name));
  }
  console.log('Verified stable descriptions and focus after immediate and microtask Close.');
  for (const [input, act] of Object.entries(presses)) {
    for (const name of ['SDK', 'CLI']) {
      for (const expanded of ['true', 'false']) {
        await settled();
        await act(name);
        await settled();
        const now = await state(name);
        assert.equal(now.expanded, expanded, `${name} after a ${input} press`);
        assert.ok(now.uncovered, `${name} is covered after a ${input} press`);
      }
    }
  }
  console.log('Verified mouse, touch and screen reader presses, and that nothing covers an open term.');
  if (process.env.GUIDEPUP_BROWSER) await checkReader(process.env.GUIDEPUP_BROWSER);
} finally {
  browser.kill();
  await exited;
  server.close();
  await rm(profile, {recursive: true, force: true, maxRetries: 4});
}
